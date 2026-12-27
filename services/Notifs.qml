pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick
import qs.config

// Notification daemon with Focus Hold & scheduled digest batching (Fitz et al. fixed windows).
// Every notification is kept (tracked) until the user dismisses it; toasts are recent ones
// still counting down. Only one notification daemon can run at a time: stop dunst / mako first.
Singleton {
    id: root

    property var records: []              // NotifRecord, newest first
    property bool dnd: false              // do not disturb: only critical ones pop up
    property bool focusBatching: false    // driven by Pomodoro while locked in
    property bool digestEnabled: Config.focusDigestEnabled
    property var digestTimes: Config.focusDigestTimes
    property string lastDigestSlot: ""    // "YYYY-MM-DD HH:MM" deduplication guard

    // Summary banner shown when a held notification batch flushes (break or scheduled window).
    property var digestToast: null        // { count, reason, slot, time }
    property real digestToastLeft: 0
    property real digestToastTotal: 12000
    property bool digestToastPaused: false

    property real tick: Date.now()        // refreshed every 20 s so relative times update
    property double lastSoundAt: 0        // rate-limits sound bursts
    property real soundVolume: Config.notifSoundVolume
    property bool soundMuted: !Config.notifSoundEnabled
    property bool soundLoaded: false

    signal openCenterRequested()

    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/deadsignal"

    readonly property int total: records.length
    readonly property int unread: records.filter(r => !r.read).length
    readonly property int held: records.filter(r => !r.read && !r.toast).length
    readonly property int heldForDigest: records.filter(r => r.batched && !r.read).length
    readonly property bool batchingActive: root.dnd || root.focusBatching || root.digestEnabled
    readonly property var toasts: records.filter(r => r.toast).slice(0, 4)

    readonly property string nextDigestLabel: {
        const _dep = Time.hhmm;
        const times = root.digestTimes || [];
        if (times.length === 0) return "--:--";
        const now = Time.date.getHours() * 60 + Time.date.getMinutes();
        const mins = [];
        for (let i = 0; i < times.length; i++) {
            const m = root.parseHhmm(times[i]);
            if (m >= 0) mins.push({ m: m, s: times[i] });
        }
        if (mins.length === 0) return "--:--";
        mins.sort((a, b) => a.m - b.m);
        for (let i = 0; i < mins.length; i++) {
            if (mins[i].m > now) return mins[i].s;
        }
        return mins[0].s;
    }

    function parseHhmm(s) {
        if (!s || typeof s !== "string") return -1;
        const parts = s.trim().split(":");
        if (parts.length !== 2) return -1;
        const h = parseInt(parts[0], 10);
        const m = parseInt(parts[1], 10);
        if (isNaN(h) || isNaN(m) || h < 0 || h > 23 || m < 0 || m > 59) return -1;
        return h * 60 + m;
    }

    function categoryOf(rec) {
        const name = ((rec.n.appName || "") + " " + (rec.n.desktopEntry || "")).toLowerCase();
        for (let i = 0; i < Config.messageApps.length; i++)
            if (name.indexOf(Config.messageApps[i]) >= 0) return "MSG";
        return "SYS";
    }

    function isBypassApp(rec) {
        if (rec.critical) return true;
        const name = ((rec.n.appName || "") + " " + (rec.n.desktopEntry || "")).toLowerCase();
        const list = Config.focusBypassNotifApps || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && name.indexOf(list[i].toLowerCase()) >= 0) return true;
        }
        return false;
    }

    // "now", "14m", "3h", "2d"
    function ago(t) {
        const s = Math.max(0, (root.tick - t) / 1000);
        if (s < 45) return "now";
        if (s < 3600) return Math.round(s / 60) + "m";
        if (s < 86400) return Math.floor(s / 3600) + "h";
        return Math.floor(s / 86400) + "d";
    }

    function plain(s) { return (s || "").replace(/<[^>]*>/g, ""); }

    function resolveSound(p) {
        if (!p) return "";
        if (p.startsWith("~/")) return Quickshell.env("HOME") + p.slice(1);
        return p.startsWith("/") ? p : Quickshell.shellPath(p);
    }

    function setSoundVolume(v) {
        root.soundVolume = Math.max(0, Math.min(1, Math.round(v * 20) / 20));
        if (root.soundVolume > 0 && root.soundMuted) root.soundMuted = false;
        saveState();
        previewTimer.restart();
    }

    function toggleSoundMute() {
        root.soundMuted = !root.soundMuted;
        saveState();
    }

    function setFocusBatching(on) {
        root.focusBatching = !!on;
    }

    function setDigestEnabled(v) {
        const next = !!v;
        if (root.digestEnabled === next) return;
        root.digestEnabled = next;
        saveState();
    }

    function playFile(path) {
        const file = root.resolveSound(path);
        if (!file || root.soundVolume <= 0.005) return;
        const vol = Math.max(0, Math.min(1, root.soundVolume)).toFixed(2);
        Quickshell.execDetached(["pw-play", "--media-role", "Notification", "--volume", vol, file]);
    }

    function previewSound() {
        if (root.soundMuted || root.soundVolume <= 0.005) return;
        root.playFile(Config.notifSoundNormal);
    }

    function playSound(rec) {
        if (root.soundMuted || root.soundVolume <= 0.005) return;
        if (!rec.toast && !rec.critical) return;
        if (root.dnd && !rec.critical) return;
        const h = rec.n.hints || ({});
        if (h["suppress-sound"] === true) return;
        const now = Date.now();
        if (!rec.critical && now - root.lastSoundAt < 350) return;

        const chosen = rec.critical ? Config.notifSoundCritical
            : root.categoryOf(rec) === "MSG" ? Config.notifSoundMessage
            : Config.notifSoundNormal;
        if (!chosen) return;

        root.lastSoundAt = now;
        root.playFile(chosen);
    }

    function saveState() { if (root.soundLoaded) soundSaveTimer.restart() }

    function receive(n) {
        n.tracked = true;

        // A replacement carries the same id: keep one entry.
        records.filter(r => r.n !== n && r.n.id === n.id).forEach(r => root.drop(r));

        let rec = records.find(r => r.n === n);
        if (!rec) {
            rec = recipe.createObject(root, { n: n });
            rec.gone.connect(() => root.drop(rec));
        }
        const bypass = root.isBypassApp(rec);
        const hold = !bypass && root.batchingActive;

        rec.time = Date.now();
        rec.read = false;
        rec.entered = false;
        rec.batched = hold && !root.dnd;
        rec.toast = !hold;
        rec.duration = rec.critical ? 0 : (n.expireTimeout > 0 ? n.expireTimeout * 1000 : Config.toastSeconds * 1000);
        rec.remaining = rec.duration;
        root.records = [rec].concat(root.records.filter(r => r !== rec));
        root.playSound(rec);
    }

    function flushDigest(reason) {
        const pending = root.records.filter(r => r.batched && !r.read);
        for (let i = 0; i < root.records.length; i++) {
            if (root.records[i].batched) root.records[i].batched = false;
        }
        if (pending.length === 0) return 0;

        root.digestToastTotal = 12000;
        root.digestToastLeft = 12000;
        root.digestToastPaused = false;
        root.digestToast = {
            count: pending.length,
            reason: reason || "manual",
            slot: Time.hhmm,
            time: Date.now()
        };
        if (!root.soundMuted && !root.dnd && Config.notifSoundNormal) {
            root.playFile(Config.notifSoundNormal);
        }
        return pending.length;
    }

    function closeDigestToast() {
        root.digestToast = null;
        root.digestToastLeft = 0;
        root.digestToastPaused = false;
    }

    function openCenter() {
        root.closeDigestToast();
        root.openCenterRequested();
    }

    function checkDigestSchedule() {
        if (!root.digestEnabled || root.dnd || root.focusBatching) return;
        const now = Time.hhmm;
        const day = Qt.formatDate(Time.date, "yyyy-MM-dd");
        const slot = day + " " + now;
        if (root.lastDigestSlot === slot) return;
        const times = root.digestTimes || [];
        for (let i = 0; i < times.length; i++) {
            if (times[i] === now) {
                root.lastDigestSlot = slot;
                root.flushDigest("schedule");
                return;
            }
        }
    }

    function sendReply(rec, text) {
        const clean = (text || "").trim();
        if (!clean || !rec || !rec.n || !rec.n.hasInlineReply) return false;
        rec.n.sendInlineReply(clean);
        rec.read = true;
        rec.batched = false;
        return true;
    }

    function drop(rec) {
        if (!root.records.includes(rec)) return;
        root.records = root.records.filter(r => r !== rec);
        rec.destroy();
    }

    function dismiss(rec) { rec.n.dismiss(); root.drop(rec); }
    function dismissApp(app) { records.filter(r => r.n.appName === app).forEach(r => root.dismiss(r)); }
    function clearAll() { records.slice().forEach(r => root.dismiss(r)); root.closeDigestToast(); }
    function markAllRead() {
        records.forEach(r => { r.read = true; r.batched = false; });
        root.closeDigestToast();
    }

    Component {
        id: recipe
        NotifRecord {}
    }

    NotificationServer {
        id: server
        keepOnReload: true
        actionsSupported: true
        bodyMarkupSupported: false
        imageSupported: false
        persistenceSupported: true
        inlineReplySupported: true
        onNotification: n => root.receive(n)
    }

    Connections {
        target: Time
        function onHhmmChanged() { root.checkDigestSchedule(); }
    }

    // After a config reload the server still holds the old ones: show them as read history.
    Component.onCompleted: {
        const old = server.trackedNotifications.values;
        for (let i = old.length - 1; i >= 0; i--) {
            const rec = recipe.createObject(root, { n: old[i] });
            rec.gone.connect(() => root.drop(rec));
            rec.read = true;
            root.records = [rec].concat(root.records);
        }
    }

    // Toast & digest countdown. Hovering a toast pauses it.
    Timer {
        interval: 100
        repeat: true
        running: root.toasts.length > 0 || root.digestToast !== null
        onTriggered: {
            root.records.forEach(r => {
                if (!r.toast || r.duration <= 0 || r.paused) return;
                r.remaining -= 100;
                if (r.remaining <= 0) r.toast = false;
            });
            if (root.digestToast !== null && !root.digestToastPaused) {
                root.digestToastLeft = Math.max(0, root.digestToastLeft - 100);
                if (root.digestToastLeft <= 0) root.closeDigestToast();
            }
        }
    }

    Timer {
        interval: 20000
        repeat: true
        running: true
        onTriggered: root.tick = Date.now()
    }

    // Plays a short chime after dragging the notification volume slider settles.
    Timer {
        id: previewTimer
        interval: 220
        onTriggered: root.previewSound()
    }

    Process {
        running: true
        command: ["mkdir", "-p", root.stateDir]
        onExited: soundFile.path = root.stateDir + "/notifs.json"
    }

    FileView {
        id: soundFile
        onLoaded: {
            try {
                const o = JSON.parse(soundFile.text());
                if (typeof o.soundVolume === "number") root.soundVolume = Math.max(0, Math.min(1, o.soundVolume));
                if (typeof o.soundMuted === "boolean") root.soundMuted = o.soundMuted;
                if (typeof o.digestEnabled === "boolean") root.digestEnabled = o.digestEnabled;
            } catch (e) {}
            root.soundLoaded = true;
            root.checkDigestSchedule();
        }
        onLoadFailed: {
            root.soundLoaded = true;
            root.checkDigestSchedule();
        }
    }

    Timer {
        id: soundSaveTimer
        interval: 400
        onTriggered: soundFile.setText(JSON.stringify({
            soundVolume: root.soundVolume,
            soundMuted: root.soundMuted,
            digestEnabled: root.digestEnabled
        }))
    }
}
