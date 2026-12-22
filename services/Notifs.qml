pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick
import qs.config

// Notification daemon. Every notification is kept (tracked) until the user dismisses it;
// toasts are just the recent ones still counting down.
// Only one notification daemon can run at a time: stop dunst / mako first.
Singleton {
    id: root

    property var records: []              // NotifRecord, newest first
    property bool dnd: false              // do not disturb: only critical ones pop up
    property real tick: Date.now()        // refreshed every 20 s so relative times update
    property double lastSoundAt: 0        // rate-limits sound bursts
    property real soundVolume: Config.notifSoundVolume
    property bool soundMuted: !Config.notifSoundEnabled
    property bool soundLoaded: false

    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/deadsignal"

    readonly property int total: records.length
    readonly property int unread: records.filter(r => !r.read).length
    readonly property int held: records.filter(r => !r.read && !r.toast).length
    readonly property var toasts: records.filter(r => r.toast).slice(0, 4)

    function categoryOf(rec) {
        const name = ((rec.n.appName || "") + " " + (rec.n.desktopEntry || "")).toLowerCase();
        for (let i = 0; i < Config.messageApps.length; i++)
            if (name.indexOf(Config.messageApps[i]) >= 0) return "MSG";
        return "SYS";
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
        saveSound();
        previewTimer.restart();
    }

    function toggleSoundMute() {
        root.soundMuted = !root.soundMuted;
        saveSound();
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

    function saveSound() { if (root.soundLoaded) soundSaveTimer.restart() }

    function receive(n) {
        n.tracked = true;

        // A replacement carries the same id: keep one entry.
        records.filter(r => r.n !== n && r.n.id === n.id).forEach(r => root.drop(r));

        let rec = records.find(r => r.n === n);
        if (!rec) {
            rec = recipe.createObject(root, { n: n });
            rec.gone.connect(() => root.drop(rec));
        }
        rec.time = Date.now();
        rec.read = false;
        rec.entered = false;
        rec.toast = !root.dnd || rec.critical;
        rec.duration = rec.critical ? 0 : (n.expireTimeout > 0 ? n.expireTimeout * 1000 : Config.toastSeconds * 1000);
        rec.remaining = rec.duration;
        root.records = [rec].concat(root.records.filter(r => r !== rec));
        root.playSound(rec);
    }

    function drop(rec) {
        if (!root.records.includes(rec)) return;
        root.records = root.records.filter(r => r !== rec);
        rec.destroy();
    }

    function dismiss(rec) { rec.n.dismiss(); root.drop(rec); }
    function dismissApp(app) { records.filter(r => r.n.appName === app).forEach(r => root.dismiss(r)); }
    function clearAll() { records.slice().forEach(r => root.dismiss(r)); }
    function markAllRead() { records.forEach(r => { r.read = true; }); }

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
        onNotification: n => root.receive(n)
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

    // Toast countdown. Hovering a toast pauses it.
    Timer {
        interval: 100
        repeat: true
        running: root.toasts.length > 0
        onTriggered: root.records.forEach(r => {
            if (!r.toast || r.duration <= 0 || r.paused) return;
            r.remaining -= 100;
            if (r.remaining <= 0) r.toast = false;
        })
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
            } catch (e) {}
            root.soundLoaded = true;
        }
        onLoadFailed: root.soundLoaded = true
    }

    Timer {
        id: soundSaveTimer
        interval: 400
        onTriggered: soundFile.setText(JSON.stringify({
            soundVolume: root.soundVolume,
            soundMuted: root.soundMuted
        }))
    }
}
