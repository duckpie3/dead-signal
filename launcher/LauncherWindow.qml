import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services
import "Fuzzy.js" as Fuzzy
import "Calc.js" as Calc

// Full-screen transparent overlay (click outside to close) holding a 640 px chamfered panel.
// Modes are chosen by prefix, or with Tab / the header tabs:
//   (none) apps   >  command   =  calculator   @  windows   #  clipboard   :  emoji
PanelWindow {
    id: win

    required property var modelData
    screen: modelData

    readonly property bool shown: LauncherState.open
        && (Hyprland.focusedMonitor === null || Hyprland.monitorFor(modelData) === Hyprland.focusedMonitor)

    visible: shown || (panel.closing && !LauncherState.instantClose)
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "deadsignal-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // ── State ─────────────────────────────────────────────
    readonly property var modes: ["apps", "cmd", "calc", "win", "clip", "emoji"]
    readonly property var prefixes: ({ apps: "", cmd: "> ", calc: "= ", win: "@ ", clip: "# ", emoji: ": " })
    readonly property var tabNames: ({ apps: "Apps", cmd: "Cmd", calc: "Calc", win: "Win", clip: "Clip", emoji: "Emoji" })

    readonly property string raw: input.text
    readonly property string mode: raw.startsWith(">") ? "cmd" : raw.startsWith("=") ? "calc" : raw.startsWith("@") ? "win"
        : raw.startsWith("#") ? "clip" : raw.startsWith(":") ? "emoji" : raw.startsWith("~") ? "theme" : "apps"
    readonly property string term: (mode === "apps" ? raw : raw.slice(1)).trim()
    property int sel: 0
    property string emojiCat: "smileys"
    property string flashText: ""
    property bool browsed: false

    readonly property bool flight: LauncherState.style === "flight"
    readonly property bool flightExpanded: !flight || mode !== "apps" || term !== "" || browsed
    readonly property bool splitMode: flight && flightExpanded && mode !== "calc"
    readonly property int emojiCols: splitMode ? 9 : 12
    // Fixed per-mode viewport height in Flight Strip so typing/filtering never shifts height within a mode.
    readonly property int splitHeight: mode === "cmd" ? 346
        : mode === "theme" ? 372
        : mode === "clip" ? 306
        : mode === "emoji" ? 304
        : 316
    readonly property color modeAccent: mode === "calc" ? Theme.brass
        : (mode === "clip" || mode === "win") ? Theme.teal
        : mode === "theme" ? Theme.sage
        : mode === "emoji" ? Theme.ash
        : Theme.copper

    function flash(t) { win.flashText = t; flashTimer.restart() }
    Timer { id: flashTimer; interval: 1600; onTriggered: win.flashText = "" }

    onShownChanged: {
        if (shown) {
            input.text = LauncherState.initialQuery;
            win.sel = 0;
            win.browsed = false;
            win.emojiCat = LauncherStore.recent.length > 0 ? "recent" : "smileys";
            Clip.refresh();
            input.forceActiveFocus();
        }
    }

    // ── Result building ───────────────────────────────────
    function catOf(entry) {
        const c = (entry.categories || []).join(";");
        if (/Network|WebBrowser|Email|Chat|InstantMessaging|P2P|FileTransfer|News/.test(c)) return "NET";
        if (/Development|IDE|TextEditor|Debugger|Programming/.test(c)) return "DEV";
        if (/AudioVideo|Audio|Video|Graphics|Player|Recorder|Photography/.test(c)) return "MEDIA";
        return "SYS";
    }

    function appItem(e, m, rel) {
        return {
            name: e.name,
            desc: e.comment || e.genericName || "",
            cat: win.catOf(e),
            tile: e.name.charAt(0).toUpperCase(),
            icon: e.icon || "",
            appId: e.id || "",
            exec: e.execString || "",
            uses: Apps.count(e),
            lastUsed: Apps.last(e),
            idx: m ? m.idx : [],
            score: m ? m.score : 0,
            rel: rel,
            run: () => Apps.launch(e)
        };
    }

    function searchApps(q) {
        const cap = win.flight ? 40 : 7;
        if (q === "") {
            const rec = Apps.recent(win.flight ? 20 : 7);
            const top = rec.length ? Math.max(1, ...rec.map(e => Apps.count(e))) : 1;
            return rec.map(e => win.appItem(e, null, Math.max(1, Math.ceil(Apps.count(e) / top * 5))));
        }
        const out = [];
        const all = Apps.entries;
        for (let i = 0; i < all.length; i++) {
            const e = all[i];
            let m = Fuzzy.match(e.name, q);
            if (!m) {
                // Fall back to generic name and keywords, ranked below any name match.
                const extra = [e.genericName || "", (e.keywords || []).join(" ")].join(" ");
                const hit = extra.toLowerCase().indexOf(q.toLowerCase()) >= 0;
                if (!hit) continue;
                m = { score: 10 - e.name.length * 0.2, idx: [] };
            }
            out.push(win.appItem(e, m, 0));
        }
        out.sort((a, b) => b.score - a.score);
        const top = out.length ? Math.max(0.001, out[0].score) : 1;
        out.forEach(o => { o.rel = Math.max(1, Math.min(5, Math.round(o.score / top * 5))); });
        return out.slice(0, cap);
    }

    function searchWindows(q) {
        const list = ToplevelManager.toplevels.values;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            const title = t.title || t.appId || "";
            const m = Fuzzy.match(title, q);
            if (!m) continue;
            const de = t.appId ? DesktopEntries.heuristicLookup(t.appId) : null;
            out.push({
                name: title,
                desc: t.appId,
                cat: "WIN",
                tile: (t.appId || title).charAt(0).toUpperCase(),
                icon: de ? (de.icon || "") : "",
                appId: t.appId || "",
                idx: m.idx,
                score: m.score,
                rel: 0,
                run: () => t.activate()
            });
        }
        out.sort((a, b) => b.score - a.score);
        const top = out.length ? Math.max(0.001, out[0].score) : 1;
        out.forEach(o => { o.rel = Math.max(1, Math.min(5, Math.round(o.score / top * 5))); });
        return win.flight ? out : out.slice(0, 7);
    }

    // `>` mode: the built-in actions. Typing filters them by name and keywords; when nothing
    // matches, the text is offered as a shell command instead.
    readonly property var actionDefs: [
        { section: "Capture", name: "Screenshot region", desc: "Drag an area · saved and copied", icon: Icons.crop,
          key: Config.actionKeys.region, instant: true, words: "screenshot capture snip area crop select",
          run: () => Capture.screenshot("region") },
        { section: "Capture", name: "Screenshot screen", desc: "The focused monitor", icon: Icons.monitor,
          key: Config.actionKeys.screen, instant: true, words: "screenshot capture monitor display full",
          run: () => Capture.screenshot("screen") },
        { section: "Capture", name: "Screenshot window", desc: "Pick a window", icon: Icons.appWindow,
          key: Config.actionKeys.window, instant: true, words: "screenshot capture window app",
          run: () => Capture.screenshot("window") },
        { section: "Capture", name: "Pick colour", desc: "Click a pixel · hex goes to the clipboard", icon: Icons.pipette,
          key: Config.actionKeys.picker, instant: true, words: "color colour picker eyedropper hex pipette",
          run: () => Capture.pick() },
        { section: "Recording",
          name: Recorder.recording ? "Stop screen recording" : "Record screen region",
          desc: Recorder.recording
              ? "Save MP4 · " + Recorder.fmt(Recorder.elapsed) + " · " + Recorder.audioLabel(Recorder.audioMode)
              : "Drag an area · MP4 (" + Recorder.audioLabel(Recorder.audioMode) + ")",
          icon: Recorder.recording ? Icons.stop : Icons.video,
          key: Config.actionKeys.recRegion, instant: true,
          words: "record video screen region area mp4 capture stop",
          run: () => Recorder.recording ? Recorder.stop() : Recorder.pick("region") },
        { section: "Recording", name: "Record full screen",
          desc: "Record the focused monitor · MP4 (" + Recorder.audioLabel(Recorder.audioMode) + ")",
          icon: Icons.video, key: Config.actionKeys.recScreen, instant: true,
          words: "record video screen monitor display full mp4 capture",
          run: () => Recorder.pick("screen") },
        { section: "Recording", name: "Record window",
          desc: "Click a window to frame · MP4 (" + Recorder.audioLabel(Recorder.audioMode) + ")",
          icon: Icons.video, key: "", instant: true,
          words: "record video window app mp4 capture",
          run: () => Recorder.pick("window") },
        { section: "Wallpaper", name: "Wallpaper picker", desc: "Preview your wallpapers · Enter to set", icon: Icons.image,
          key: Config.actionKeys.wallpaper, words: "wallpaper background backdrop image picture change",
          run: () => Wallpapers.show() },
        { section: "Focus",
          name: Pomodoro.active ? (Pomodoro.running ? "Pause focus session" : "Resume focus session") : "Start focus session",
          desc: Pomodoro.active
              ? Pomodoro.modeLabel(Pomodoro.mode) + " · " + Pomodoro.fmt(Pomodoro.secsLeft) + (Pomodoro.currentGoal !== "" ? " · " + Pomodoro.currentGoal : "")
              : (Pomodoro.openTodayCount > 0 ? "01 · " + Pomodoro.todayTasks[0].title : (Pomodoro.resumeNote !== "" ? "Resume: " + Pomodoro.resumeNote : "Ignition, Pomodoro, or Flowtime")),
          icon: Pomodoro.isIgnition ? Icons.zap : Icons.tomato, key: Config.actionKeys.focus || "",
          words: "pomodoro timer focus ignition flowtime work break start pause task",
          run: () => Pomodoro.toggleOrPrompt() },
        { section: "Focus",
          name: "Tie-break & start focus",
          desc: Pomodoro.openTodayCount > 0
              ? "Pick from " + Pomodoro.openTodayCount + " Today tasks and start " + Pomodoro.modeLabel(Pomodoro.mode)
              : "Opens Start prompt when Today queue is empty",
          icon: Icons.shuffle, key: "",
          words: "tie break random decide pick task focus start",
          run: () => Pomodoro.tieBreakStart("") },
        { section: "Focus",
          name: "Thought offload (quick capture)",
          desc: Pomodoro.openOffloadCount > 0 ? Pomodoro.openOffloadCount + " open thoughts · dump and return immediately" : "Dump an intrusive thought without switching workspaces",
          icon: Icons.note, key: Config.actionKeys.offload || "",
          words: "thought offload scratchpad capture note focus brain dump",
          run: () => Pomodoro.openOffload() },
        { section: "Focus",
          name: "End block & log next step",
          desc: Pomodoro.active && Pomodoro.phase === "focus"
              ? "Save Ready-to-Resume note and enter break"
              : "Start a focus session first",
          icon: Icons.check, key: "",
          words: "close end focus block ready to resume closure break",
          run: () => Pomodoro.active ? Pomodoro.requestClosure("break") : Pomodoro.openStartPrompt("") },
        { section: "Focus",
          name: "Flush notification digest",
          desc: Notifs.heldForDigest > 0
              ? "Release " + Notifs.heldForDigest + " held notifications now"
              : "Next scheduled digest: " + Notifs.nextDigestLabel,
          icon: Icons.inbox, key: "",
          words: "digest notification batch flush release messages",
          run: () => { if (Notifs.flushDigest("manual") === 0) Notifs.openCenter(); } },
        { section: "Appearance", name: "Theme selector", desc: "Pick a colour theme · " + Themes.palette.label,
          icon: Icons.palette, key: Config.actionKeys.theme, keep: true,
          words: "theme appearance colour color scheme dark light palette",
          run: () => win.openThemes() },
        { section: "Appearance",
          name: "Launcher style · " + (LauncherState.style === "flight" ? "Flight Strip" : "Classic"),
          desc: "Toggle between Flight Strip (split inspector) and Classic",
          icon: Icons.appWindow, key: "", keep: true,
          words: "launcher style layout flight strip classic spotlight inspector",
          run: () => {
              LauncherState.setStyle("toggle");
              win.flash(LauncherState.style === "flight" ? "FLIGHT STRIP" : "CLASSIC");
          } }
    ]

    function searchActions(q) {
        const defs = win.actionDefs;
        const out = [];
        for (let i = 0; i < defs.length; i++) {
            let m = q === "" ? { score: 0, idx: [] } : Fuzzy.match(defs[i].name, q);
            if (!m) {
                if (defs[i].words.indexOf(q.toLowerCase()) < 0) continue;
                m = { score: 5, idx: [] };
            }
            out.push(Object.assign({ action: true, order: i }, defs[i], { idx: m.idx, score: m.score }));
        }
        if (q !== "") out.sort((a, b) => b.score - a.score || a.order - b.order);
        if (out.length === 0 && q !== "")
            return [{
                name: "Run " + q + " as command", desc: "Not an action", cat: "CMD", tile: ">_", idx: [], rel: 0,
                run: () => Quickshell.execDetached(["sh", "-c", q])
            }];
        return out;
    }

    readonly property var calc: mode === "calc" ? Calc.evaluate(term) : ({ ok: false, empty: true, error: "" })

    readonly property var results: {
        if (mode === "apps")
            return win.searchApps(term);
        if (mode === "win")
            return win.searchWindows(term);
        if (mode === "cmd")
            return win.searchActions(term);
        if (mode === "theme")
            return win.searchThemes(term);
        if (mode === "clip")
            return Clip.available ? Clip.search(term) : [];
        if (mode === "emoji")
            return Emoji.list(win.emojiCat, term);
        // calc
        if (!calc.ok) return [];
        return [
            { name: "Copy result", desc: "", cat: "CALC", tile: "C", idx: [], rel: 0,
              run: () => Quickshell.execDetached(Config.copyCommand.concat([calc.text])) },
            { name: "Type into focused window", desc: "", cat: "CALC", tile: "T", idx: [], rel: 0,
              run: () => Quickshell.execDetached(Config.typeCommand.concat([calc.text])) }
        ];
    }

    readonly property int selIdx: Math.min(sel, Math.max(0, results.length - 1))

    // Clipboard: six rows at a time, with a section heading where Pinned turns into Recent.
    readonly property int clipStart: Math.max(0, Math.min(selIdx - 5, results.length - 6))
    readonly property var clipRows: {
        if (mode !== "clip") return [];
        const out = [];
        const end = Math.min(results.length, clipStart + 6);
        const grp = e => term !== "" ? "Matches" : (e.pinned ? "Pinned" : "Recent");
        for (let i = clipStart; i < end; i++) {
            const g = grp(results[i]);
            out.push({ e: results[i], i: i, head: g, showHead: i === clipStart || g !== grp(results[i - 1]) });
        }
        return out;
    }
    // Theme selector: seven rows at a time, scrolling with the highlight.
    readonly property int themeStart: Math.max(0, Math.min(selIdx - 6, results.length - 7))
    readonly property var themeRows: {
        if (mode !== "theme") return [];
        const out = [];
        const end = Math.min(results.length, themeStart + 7);
        for (let i = themeStart; i < end; i++) out.push({ e: results[i], i: i });
        return out;
    }
    // Flight Strip scrollable lists: keep all rows so Flickable can scroll cleanly.
    readonly property var flightCmdRows: {
        if (mode !== "cmd") return [];
        const out = [];
        for (let i = 0; i < results.length; i++) {
            const cur = results[i];
            const prev = i > 0 ? results[i - 1] : null;
            const head = !prev || prev.section !== cur.section || !!prev.action !== !!cur.action;
            out.push({ e: cur, i: i, head: head });
        }
        return out;
    }
    readonly property var flightClipRows: {
        if (mode !== "clip") return [];
        const out = [];
        const grp = e => term !== "" ? "Matches" : (e.pinned ? "Pinned" : "Recent");
        for (let i = 0; i < results.length; i++) {
            const g = grp(results[i]);
            out.push({ e: results[i], i: i, head: g, showHead: i === 0 || g !== grp(results[i - 1]) });
        }
        return out;
    }
    // Flight Strip actions list (Classic doesn't use this; kept for compatibility if needed).
    readonly property int cmdStart: Math.max(0, Math.min(selIdx - 6, results.length - 7))
    readonly property var cmdRows: {
        if (mode !== "cmd") return [];
        const out = [];
        const end = Math.min(results.length, cmdStart + 7);
        for (let i = cmdStart; i < end; i++) {
            const cur = results[i];
            const prev = i > cmdStart ? results[i - 1] : null;
            const head = !prev || prev.section !== cur.section || !!prev.action !== !!cur.action;
            out.push({ e: cur, i: i, head: head });
        }
        return out;
    }
    readonly property var curClip: mode === "clip" && results.length > 0 ? results[selIdx] : null
    onCurClipChanged: if (curClip) Clip.want(curClip)
    readonly property var emptyClip: ({ id: "", kind: "TEXT", preview: "", text: "", pinned: false, ts: 0, size: "", w: 0, h: 0 })

    readonly property var curItem: {
        if (win.mode === "clip") return win.curClip;
        if (win.results.length > 0) return win.results[win.selIdx];
        if (win.noMatch) return { name: "Run " + win.term + " as command", desc: "Not found in applications", cat: "CMD", tile: ">_", icon: "", isFallback: true };
        return null;
    }

    readonly property var pins: (mode === "apps" && term === "") ? Apps.pinned(8) : []
    readonly property bool noMatch: mode === "apps" && term !== "" && results.length === 0

    function run(item) {
        if (!item.keep) {
            if (item.instant) LauncherState.hideImmediate();
            else LauncherState.hide();
        }
        item.run();
    }

    // The theme selector is a menu of its own, entered from the `>` list. Backspace on its empty
    // prompt goes back there.
    function openThemes() {
        input.text = "~ ";
        input.cursorPosition = input.text.length;
        input.forceActiveFocus();
        Themes.rescan();
    }

    function searchThemes(q) {
        const out = [];
        const list = Themes.list;
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            const m = q === "" ? { score: 0, idx: [] } : Fuzzy.match(t.label, q);
            if (!m) continue;
            out.push({ id: t.id, label: t.label, theme: t, idx: m.idx, score: m.score, order: i, keep: true,
                       run: () => Themes.set(t.id) });
        }
        if (q !== "") out.sort((a, b) => b.score - a.score || a.order - b.order);
        return out;
    }

    // Entering the selector puts the highlight on the current theme.
    onModeChanged: if (mode === "theme") Qt.callLater(() => {
        const at = win.results.findIndex(r => r.id === Themes.palette.id);
        win.sel = Math.max(0, at);
    })

    // Enter. Shift+Enter in clipboard mode only copies.
    function activate(item, alt) {
        if (!item) return;
        if (mode === "clip") { LauncherState.hide(); Clip.paste(item, alt); return; }
        if (mode === "emoji") { LauncherState.hide(); Emoji.insert(item); return; }
        win.run(item);
    }

    function cycleMode(dir) {
        const i = (modes.indexOf(mode) + dir + modes.length) % modes.length;
        input.text = prefixes[modes[i]] + (modes[i] === "calc" ? "" : term);
        input.cursorPosition = input.text.length;
    }

    function setMode(name) {
        input.text = prefixes[name] + (name === "calc" ? "" : term);
        input.cursorPosition = input.text.length;
        input.forceActiveFocus();
    }

    // ── Backdrop scrim & click outside closes ─────────────
    Connections {
        target: LauncherState
        function onInstantCloseChanged() {
            if (LauncherState.instantClose) panel.snapClosed();
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.dim(0.36)
        opacity: win.shown ? 1 : 0
        Behavior on opacity {
            enabled: !LauncherState.instantClose && !Theme.reduceMotion
            NumberAnimation {
                duration: win.shown ? Theme.animMed : 150
                easing.type: win.shown ? Easing.OutCubic : Easing.InCubic
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: win.shown
        onClicked: LauncherState.hide()
    }

    ScanReveal {
        id: panel
        active: win.shown
        reverseOnClose: !LauncherState.instantClose
        duration: Theme.reduceMotion ? 0 : 290
        closeDuration: Theme.reduceMotion ? 0 : 150
        width: win.flight ? (win.flightExpanded ? 780 : 600) : 640
        height: column.implicitHeight + 2
        x: Math.round((parent.width - width) / 2)
        y: Math.round(parent.height * (win.flight && !win.flightExpanded ? 0.22 : 0.15))

        Behavior on width {
            enabled: panel.settled && !Theme.reduceMotion
            NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutQuart }
        }
        Behavior on y {
            enabled: panel.settled && !Theme.reduceMotion
            NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutQuart }
        }
        Behavior on height {
            enabled: panel.settled && !Theme.reduceMotion
            NumberAnimation {
                duration: Theme.animMs
                easing.type: Easing.OutCubic
            }
        }

        // Swallow clicks that land on the panel background.
        MouseArea { anchors.fill: parent }

        Chamfer { anchors.fill: parent; cut: 10; fillColor: Theme.steel }
        Chamfer { anchors.fill: parent; anchors.margins: 1; cut: 9; fillColor: Theme.panel }

        // Mode-tinted top accent beam in Flight Strip style.
        Rectangle {
            visible: win.flight
            x: 10
            y: 1
            width: parent.width - 12
            height: 2
            color: win.modeAccent
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        ColumnLayout {
            id: column
            x: 1
            y: 1
            width: parent.width - 2
            spacing: 0

            // ── Query ─────────────────────────────────────
            Item {
                Layout.fillWidth: true
                implicitHeight: 52

                Chamfer {
                    anchors.fill: parent
                    cutTL: 9
                    cutBR: (win.flight && !win.flightExpanded && win.pins.length === 0) ? 9 : 0
                    fillColor: Theme.bg
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 12
                    spacing: 12

                    Glyph {
                        path: Icons.search
                        size: 16
                        color: win.flight ? win.modeAccent : Theme.ash
                        Behavior on color { ColorAnimation { duration: Theme.animMs } }
                    }

                    TextInput {
                        id: input
                        Layout.fillWidth: true
                        color: Theme.ivory
                        selectionColor: Theme.steel
                        selectedTextColor: Theme.ivory
                        font.family: Theme.mono
                        font.pixelSize: 15
                        clip: true
                        focus: true
                        cursorDelegate: Rectangle {
                            width: 2
                            color: Theme.copper
                            SequentialAnimation on opacity {
                                running: win.shown && !Theme.reduceMotion
                                loops: Animation.Infinite
                                NumberAnimation { from: 1.0; to: 0.25; duration: 520; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.25; to: 1.0; duration: 520; easing.type: Easing.InOutSine }
                            }
                        }
                        onTextChanged: {
                            win.sel = 0;
                            flightScroll.scrollTo(0);
                        }

                        Text {
                            visible: input.text === ""
                            text: "Search apps, > command, = math, @ window, # clipboard, : emoji"
                            color: Theme.dust
                            font: input.font
                        }

                        Keys.onPressed: event => {
                            const n = win.results.length;
                            const ctrl = event.modifiers & Qt.ControlModifier;
                            const shift = event.modifiers & Qt.ShiftModifier;
                            if (win.mode === "emoji" && !ctrl) {
                                const step = event.key === Qt.Key_Right ? 1 : event.key === Qt.Key_Left ? -1
                                    : event.key === Qt.Key_Down ? win.emojiCols : event.key === Qt.Key_Up ? -win.emojiCols : 0;
                                if (step !== 0) {
                                    if (n > 0) win.sel = Math.max(0, Math.min(n - 1, win.selIdx + step));
                                    event.accepted = true;
                                    return;
                                }
                            }
                            if (win.mode === "clip" && ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_D)) {
                                const cur = n > 0 ? win.results[win.selIdx] : null;
                                if (cur && event.key === Qt.Key_P) win.flash(Clip.togglePin(cur) ? (cur.pinned ? "UNPINNED" : "PINNED") : "TEXT ONLY");
                                else if (cur) { Clip.remove(cur); win.flash("REMOVED"); }
                                event.accepted = true;
                                return;
                            }
                            if (win.mode === "theme" && event.key === Qt.Key_Backspace && win.term === "" && input.text.length <= 2) {
                                input.text = "> ";
                                input.cursorPosition = 2;
                                event.accepted = true;
                                return;
                            }
                            if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N)) {
                                if (win.flight && !win.flightExpanded) {
                                    win.browsed = true;
                                    win.sel = 0;
                                } else if (n > 0) {
                                    win.sel = (win.sel + 1) % n;
                                    if (win.splitMode && win.mode !== "emoji") Qt.callLater(flightScroll.ensureSelVisible);
                                }
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_P)) {
                                if (win.flight && !win.flightExpanded) {
                                    win.browsed = true;
                                    win.sel = Math.max(0, n - 1);
                                } else if (n > 0) {
                                    win.sel = (win.sel + n - 1) % n;
                                    if (win.splitMode && win.mode !== "emoji") Qt.callLater(flightScroll.ensureSelVisible);
                                }
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Tab) {
                                win.cycleMode(1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Backtab) {
                                win.cycleMode(-1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                if (win.flight && !win.flightExpanded) win.browsed = true;
                                else if (n > 0) win.activate(win.results[Math.min(win.sel, n - 1)], shift);
                                else if (win.noMatch) win.run({ run: () => Quickshell.execDetached(["sh", "-c", win.term]) });
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Escape) {
                                LauncherState.hide();
                                event.accepted = true;
                            } else if ((event.modifiers & Qt.AltModifier) && event.key >= Qt.Key_1 && event.key <= Qt.Key_8) {
                                const p = win.pins[event.key - Qt.Key_1];
                                if (p) win.run({ run: () => Apps.launch(p) });
                                event.accepted = true;
                            }
                        }
                    }

                    Mono {
                        visible: !win.flight || win.flightExpanded
                        color: Theme.ash
                        text: win.mode === "apps" || win.mode === "win" || win.mode === "clip"
                            ? String(win.results.length).padStart(2, "0") + "/" + String(win.mode === "apps" ? Apps.entries.length
                                : win.mode === "clip" ? Clip.entries.length + LauncherStore.pins.length
                                : ToplevelManager.toplevels.values.length).padStart(2, "0")
                            : win.mode === "emoji" ? String(win.results.length).padStart(2, "0")
                            : win.mode === "cmd" && win.term !== "" && win.results.length > 0 && win.results[0].action
                                ? String(win.results.length).padStart(2, "0") + "/" + String(win.actionDefs.length).padStart(2, "0")
                            : win.mode.toUpperCase()
                    }

                    Row {
                        visible: !win.flight || win.flightExpanded
                        spacing: 4
                        Repeater {
                            model: win.modes
                            ModeTab {
                                required property string modelData
                                hPad: 8
                                label: win.tabNames[modelData]
                                active: win.mode === modelData
                                accent: modelData === "calc" ? Theme.brass
                                      : (modelData === "clip" || modelData === "win") ? Theme.teal
                                      : modelData === "emoji" ? Theme.ash
                                      : Theme.copper
                                onClicked: win.setMode(modelData)
                            }
                        }
                    }

                    // Compact Flight Strip hints when empty.
                    RowLayout {
                        visible: win.flight && !win.flightExpanded
                        spacing: 10
                        Keycap { key: "↓"; label: "Recent" }
                        Keycap { key: "Tab"; label: "Modes" }
                    }
                }
            }

            // ── Flight Strip compact pin ribbon (empty state) ────
            Item {
                visible: win.flight && !win.flightExpanded && win.pins.length > 0
                Layout.fillWidth: true
                implicitHeight: 38

                Chamfer {
                    anchors.fill: parent
                    cutTL: 0
                    cutBR: 9
                    fillColor: Theme.panel
                }
                Rectangle { width: parent.width; height: 1; color: Theme.steel }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 6

                    Repeater {
                        model: win.pins.slice(0, 5)
                        Item {
                            id: chip
                            required property var modelData
                            required property int index

                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: 26

                            Chamfer {
                                anchors.fill: parent
                                cut: 4
                                fillColor: chipMouse.containsMouse ? Theme.steel : Theme.bg
                                Behavior on fillColor { ColorAnimation { duration: Theme.animMs } }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 7
                                spacing: 6

                                AppTile {
                                    size: 18
                                    cut: 3
                                    framed: false
                                    iconRatio: 0.85
                                    iconName: chip.modelData.icon || ""
                                    letter: chip.modelData.name.charAt(0).toUpperCase()
                                    tileBg: "transparent"
                                    letterColor: Theme.brass
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: chip.modelData.name
                                    color: chipMouse.containsMouse ? Theme.ivory : Theme.ash
                                    font.family: Theme.sans
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                                Mono {
                                    text: String(chip.index + 1)
                                    font.pixelSize: 9
                                    color: Theme.dust
                                }
                            }

                            MouseArea {
                                id: chipMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.run({ run: () => Apps.launch(chip.modelData) })
                            }
                        }
                    }

                    // Expand to Recent list with a click.
                    Item {
                        implicitWidth: 26
                        implicitHeight: 26
                        Chamfer {
                            anchors.fill: parent
                            cut: 4
                            fillColor: expMouse.containsMouse ? Theme.steel : Theme.bg
                            Behavior on fillColor { ColorAnimation { duration: Theme.animMs } }
                        }
                        Glyph {
                            anchors.centerIn: parent
                            path: Icons.chevRight
                            size: 11
                            rotation: 90
                            color: expMouse.containsMouse ? Theme.ivory : Theme.dust
                        }
                        MouseArea {
                            id: expMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.browsed = true
                        }
                    }
                }
            }

            // ── Flight Strip Split View (list + live inspector) ──
            RowLayout {
                visible: win.splitMode
                Layout.fillWidth: true
                spacing: 0

                // Left column: fixed per-mode height with Flickable scrolling + 12-segment scrollbar.
                Item {
                    id: flightLeftWrap
                    Layout.fillWidth: true
                    Layout.preferredHeight: win.splitHeight
                    implicitHeight: win.splitHeight
                    clip: true

                    Flickable {
                        id: flightScroll
                        visible: win.mode !== "emoji"
                        anchors.fill: parent
                        anchors.rightMargin: flightScroll.needsScroll ? 9 : 0
                        contentWidth: width
                        contentHeight: flightLeft.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: true

                        readonly property bool needsScroll: contentHeight > height + 1
                        readonly property real maxY: Math.max(0, contentHeight - height)

                        function scrollTo(y) {
                            contentY = Math.max(0, Math.min(maxY, y));
                        }

                        // Keep the keyboard-selected item (and its section header if first) inside the viewport.
                        function ensureSelVisible() {
                            if (!needsScroll || win.mode === "emoji") return;
                            let topY = 0;
                            let h = 40;
                            let idx = win.selIdx;
                            if (win.mode === "apps" || win.mode === "win") {
                                topY = 30 + idx * 40;
                                h = 40;
                                if (idx === 0) { topY = 0; h = 70; }
                            } else if (win.mode === "theme") {
                                topY = 30 + idx * 48;
                                h = 48;
                                if (idx === 0) { topY = 0; h = 78; }
                            } else if (win.mode === "cmd") {
                                const rows = win.flightCmdRows;
                                let y = 0;
                                for (let i = 0; i < rows.length && i <= idx; i++) {
                                    const hh = rows[i].head ? 30 : 0;
                                    if (i === idx) { topY = hh > 0 && i === 0 ? 0 : y; h = hh > 0 ? 70 : 40; }
                                    y += hh + 40;
                                }
                            } else if (win.mode === "clip") {
                                const rows = win.flightClipRows;
                                let y = 0;
                                for (let i = 0; i < rows.length && i <= idx; i++) {
                                    const hh = rows[i].showHead ? 30 : 0;
                                    if (i === idx) { topY = hh > 0 && i === 0 ? 0 : y; h = hh > 0 ? 70 : 40; }
                                    y += hh + 40;
                                }
                            }
                            if (topY < contentY) scrollTo(topY);
                            else if (topY + h > contentY + height) scrollTo(topY + h - height);
                        }

                        Behavior on contentY {
                            enabled: !Theme.reduceMotion && !flightScroll.dragging && !sbMouse.pressed
                            NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
                        }

                        ColumnLayout {
                            id: flightLeft
                            width: flightScroll.width
                            spacing: 0

                            // Apps / Windows
                            SectionLabel {
                                visible: (win.mode === "apps" || win.mode === "win") && (win.results.length > 0 || win.noMatch)
                                leftText: win.noMatch ? "No match"
                                    : win.mode === "win" ? "Open windows"
                                    : win.term === "" ? "Recent" : "Matches"
                                leftColor: win.noMatch ? Theme.rust : Theme.dust
                                rightText: win.noMatch ? "Fallback" : ""
                            }
                            Repeater {
                                model: (win.splitMode && (win.mode === "apps" || win.mode === "win")) ? win.results : []
                                ResultRow {
                                    required property var modelData
                                    required property int index
                                    compact: true
                                    item: modelData
                                    selected: index === Math.min(win.sel, win.results.length - 1)
                                    onHovered: win.sel = index
                                    onActivated: win.run(modelData)
                                }
                            }
                            ResultRow {
                                visible: win.splitMode && win.noMatch
                                compact: true
                                item: ({ name: "Run " + win.term + " as command", desc: "Not found in applications", cat: "CMD", tile: ">_", icon: "", idx: [], rel: 0 })
                                selected: true
                                onActivated: win.run({ run: () => Quickshell.execDetached(["sh", "-c", win.term]) })
                            }

                            // Actions (`>`)
                            Repeater {
                                model: (win.splitMode && win.mode === "cmd") ? win.flightCmdRows : []
                                ColumnLayout {
                                    id: fAct
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 0

                                    SectionLabel {
                                        visible: fAct.modelData.head
                                        leftText: fAct.modelData.e.action ? fAct.modelData.e.section : "No match"
                                        leftColor: fAct.modelData.e.action ? Theme.dust : Theme.rust
                                    }
                                    ActionRow {
                                        visible: !!fAct.modelData.e.action
                                        item: fAct.modelData.e
                                        selected: fAct.modelData.i === win.selIdx
                                        onHovered: win.sel = fAct.modelData.i
                                        onActivated: win.run(fAct.modelData.e)
                                    }
                                    ResultRow {
                                        visible: !fAct.modelData.e.action
                                        compact: true
                                        item: fAct.modelData.e
                                        selected: fAct.modelData.i === win.selIdx
                                        onHovered: win.sel = fAct.modelData.i
                                        onActivated: win.run(fAct.modelData.e)
                                    }
                                }
                            }

                            // Themes (`~`)
                            SectionLabel {
                                visible: win.splitMode && win.mode === "theme"
                                leftText: win.results.length > 0 ? "Themes" : "No theme matches"
                                leftColor: win.results.length > 0 ? Theme.dust : Theme.rust
                                rightText: win.results.length > 0 ? Config.actionKeys.theme + " · next" : ""
                            }
                            Repeater {
                                model: (win.splitMode && win.mode === "theme") ? win.results : []
                                ThemeRow {
                                    required property var modelData
                                    required property int index
                                    item: modelData
                                    selected: index === win.selIdx
                                    onHovered: win.sel = index
                                    onActivated: win.run(modelData)
                                }
                            }

                            // Clipboard (`#`)
                            Repeater {
                                model: (win.splitMode && win.mode === "clip") ? win.flightClipRows : []
                                ColumnLayout {
                                    id: fClip
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 0

                                    SectionLabel {
                                        visible: fClip.modelData.showHead
                                        leftText: fClip.modelData.head
                                        rightText: "Age"
                                        rightPad: 18
                                    }
                                    ClipRow {
                                        entry: fClip.modelData.e
                                        query: win.term
                                        selected: fClip.modelData.i === win.selIdx
                                        onHovered: win.sel = fClip.modelData.i
                                        onActivated: win.activate(fClip.modelData.e, false)
                                    }
                                }
                            }

                            RowLayout {
                                visible: win.splitMode && win.mode === "clip" && win.results.length === 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: 100
                                Item { Layout.fillWidth: true }
                                Mono {
                                    text: !Clip.available ? "MISSING" : Clip.entries.length + LauncherStore.pins.length === 0 ? "EMPTY" : "NO MATCH"
                                    color: Theme.rust
                                }
                                Txt {
                                    text: !Clip.available ? "needs cliphist and wl-clipboard"
                                        : Clip.entries.length + LauncherStore.pins.length === 0 ? "copy something first"
                                        : "nothing matches “" + win.term + "”"
                                    color: Theme.dust
                                }
                                Item { Layout.fillWidth: true }
                            }

                            Item { implicitHeight: 6 }
                        }
                    }

                    // Dead Signal 12-segment scrollbar (matching EmojiPane).
                    Item {
                        id: sbTrack
                        visible: win.mode !== "emoji" && flightScroll.needsScroll
                        anchors.right: parent.right
                        anchors.rightMargin: 3
                        anchors.top: parent.top
                        anchors.topMargin: 8
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 8
                        width: 6

                        readonly property int segCount: 12
                        readonly property real segH: Math.max(8, Math.floor((height - (segCount - 1) * 2) / segCount))
                        readonly property real frac: flightScroll.contentHeight > 0 ? flightScroll.height / flightScroll.contentHeight : 1
                        readonly property int lit: Math.max(2, Math.min(segCount, Math.round(segCount * frac)))
                        readonly property int from: flightScroll.maxY > 0
                            ? Math.round((segCount - lit) * (flightScroll.contentY / flightScroll.maxY))
                            : 0

                        Column {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Repeater {
                                model: sbTrack.segCount
                                Rectangle {
                                    required property int index
                                    width: 3
                                    height: sbTrack.segH
                                    color: index >= sbTrack.from && index < sbTrack.from + sbTrack.lit
                                        ? (sbMouse.containsMouse || sbMouse.pressed ? Theme.ivory : Theme.ash)
                                        : Theme.steel
                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                }
                            }
                        }

                        MouseArea {
                            id: sbMouse
                            anchors.fill: parent
                            anchors.leftMargin: -4
                            anchors.rightMargin: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            function jump(my) {
                                const t = Math.max(0, Math.min(1, my / Math.max(1, sbTrack.height)));
                                flightScroll.scrollTo(t * flightScroll.maxY);
                            }
                            onPressed: m => jump(m.y)
                            onPositionChanged: m => { if (pressed) jump(m.y); }
                        }
                    }

                    // Emoji (`:`)
                    EmojiPane {
                        visible: win.splitMode && win.mode === "emoji"
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        cols: 9
                        rows: 5
                        showDetail: false
                        items: (win.splitMode && win.mode === "emoji") ? win.results : []
                        sel: win.selIdx
                        cat: win.emojiCat
                        query: win.term
                        onHovered: i => win.sel = i
                        onActivated: i => win.activate(win.results[i], false)
                        onCatPicked: id => {
                            win.emojiCat = id;
                            input.text = win.prefixes.emoji;
                            input.cursorPosition = input.text.length;
                            win.sel = 0;
                        }
                    }
                }

                // Right column: live telemetry & preview inspector.
                FlightInspector {
                    Layout.preferredWidth: 326
                    Layout.preferredHeight: win.splitHeight
                    Layout.fillHeight: true
                    mode: win.mode
                    item: win.curItem
                    clipEntry: win.curClip
                    emojiCat: win.emojiCat
                    fallbackCmd: win.noMatch ? win.term : ""
                }
            }

            // ── Calculator result ─────────────────────────
            SectionLabel {
                visible: win.mode === "calc"
                leftText: "Result"
                rightText: "Exact · base 10"
            }
            CalcView {
                visible: win.mode === "calc"
                Layout.bottomMargin: 10
                calc: win.calc
                expression: win.term
            }

            // ── Pinned (empty query, Classic mode) ────────
            SectionLabel {
                visible: !win.flight && win.pins.length > 0
                leftText: "Pinned"
                rightText: "Alt + 1–" + win.pins.length
            }
            GridLayout {
                visible: !win.flight && win.pins.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.bottomMargin: 6
                columns: 4
                columnSpacing: 8
                rowSpacing: 8

                Repeater {
                    model: !win.flight ? win.pins : []
                    PinTile {
                        required property var modelData
                        required property int index
                        number: index + 1
                        name: modelData.name
                        icon: modelData.icon || ""
                        cat: win.catOf(modelData)
                        onActivated: win.run({ run: () => Apps.launch(modelData) })
                    }
                }
            }

            // ── Results (Classic mode) ────────────────────
            SectionLabel {
                visible: !win.flight && win.mode !== "calc" && win.mode !== "clip" && win.mode !== "emoji" && win.mode !== "cmd" && win.mode !== "theme" && (win.results.length > 0 || win.noMatch)
                leftText: win.noMatch ? "No match"
                    : win.mode === "win" ? "Windows"
                    : win.term === "" ? "Recent" : "Matches"
                leftColor: win.noMatch ? Theme.rust : Theme.dust
                rightText: win.noMatch ? "Fallback" : win.mode === "apps" ? (win.term === "" ? "Use" : "Rel") : ""
                rightPad: win.noMatch ? 0 : 18
            }

            ColumnLayout {
                visible: !win.flight
                Layout.fillWidth: true
                Layout.bottomMargin: 6
                spacing: 0

                Repeater {
                    model: win.flight || win.mode === "clip" || win.mode === "emoji" || win.mode === "cmd" || win.mode === "theme" ? [] : win.results
                    ResultRow {
                        required property var modelData
                        required property int index
                        item: modelData
                        selected: index === Math.min(win.sel, win.results.length - 1)
                        onHovered: win.sel = index
                        onActivated: win.run(modelData)
                    }
                }

                // No app matched: offer the query as a command or a web search.
                ResultRow {
                    visible: !win.flight && win.noMatch
                    item: ({ name: "Run " + win.term + " as command", desc: "Not found in applications", cat: "CMD", tile: ">_", icon: "", idx: [], rel: 0 })
                    selected: true
                    onActivated: win.run({ run: () => Quickshell.execDetached(["sh", "-c", win.term]) })
                }
            }

            // ── Actions (`>`, Classic mode) ───────────────
            ColumnLayout {
                visible: !win.flight && win.mode === "cmd"
                Layout.fillWidth: true
                Layout.bottomMargin: 6
                spacing: 0

                Repeater {
                    model: !win.flight && win.mode === "cmd" ? win.results : []

                    ColumnLayout {
                        id: act
                        required property var modelData
                        required property int index
                        readonly property bool head: index === 0 || win.results[index - 1].section !== modelData.section
                                                      || !!win.results[index - 1].action !== !!modelData.action
                        Layout.fillWidth: true
                        spacing: 0

                        SectionLabel {
                            visible: act.head
                            leftText: act.modelData.action ? act.modelData.section : "No match"
                            leftColor: act.modelData.action ? Theme.dust : Theme.rust
                            rightText: !act.modelData.action ? "Fallback"
                                : act.modelData.section === "Capture" ? "Saved to " + Config.screenshotDir
                                : act.modelData.section === "Recording" ? "Saved to " + Config.recordingDir
                                : act.modelData.section === "Wallpaper" ? Config.wallpaperDir
                                : ""
                        }
                        ActionRow {
                            visible: !!act.modelData.action
                            item: act.modelData
                            selected: act.index === win.selIdx
                            onHovered: win.sel = act.index
                            onActivated: win.run(act.modelData)
                        }
                        ResultRow {
                            visible: !act.modelData.action
                            item: act.modelData
                            selected: act.index === win.selIdx
                            onHovered: win.sel = act.index
                            onActivated: win.run(act.modelData)
                        }
                    }
                }
            }

            // ── Clipboard ─────────────────────────────────
            // ── Theme selector (`~`, Classic mode) ────────
            ColumnLayout {
                visible: !win.flight && win.mode === "theme"
                Layout.fillWidth: true
                Layout.bottomMargin: 6
                spacing: 0

                SectionLabel {
                    leftText: win.results.length > 0 ? "Themes" : "No theme matches"
                    leftColor: win.results.length > 0 ? Theme.dust : Theme.rust
                    rightText: win.results.length > 0 ? Config.actionKeys.theme + " · next" : ""
                }
                Repeater {
                    model: !win.flight ? win.themeRows : []
                    ThemeRow {
                        required property var modelData
                        item: modelData.e
                        selected: modelData.i === win.selIdx
                        onHovered: win.sel = modelData.i
                        onActivated: win.run(modelData.e)
                    }
                }
            }

            ColumnLayout {
                visible: !win.flight && win.mode === "clip"
                Layout.fillWidth: true
                Layout.bottomMargin: 6
                spacing: 0

                Repeater {
                    model: !win.flight ? 6 : 0
                    ColumnLayout {
                        id: clipSlot
                        required property int index
                        readonly property var row: win.clipRows[index]
                        visible: row !== undefined
                        Layout.fillWidth: true
                        spacing: 0

                        SectionLabel {
                            visible: clipSlot.row !== undefined && clipSlot.row.showHead
                            leftText: clipSlot.row ? clipSlot.row.head : ""
                            rightText: "Age"
                            rightPad: 18
                        }
                        ClipRow {
                            entry: clipSlot.row ? clipSlot.row.e : win.emptyClip
                            query: win.term
                            selected: clipSlot.row !== undefined && clipSlot.row.i === win.selIdx
                            onHovered: if (clipSlot.row) win.sel = clipSlot.row.i
                            onActivated: if (clipSlot.row) win.activate(clipSlot.row.e, false)
                        }
                    }
                }

                RowLayout {
                    visible: win.results.length === 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 80
                    Item { Layout.fillWidth: true }
                    Mono {
                        text: !Clip.available ? "MISSING" : Clip.entries.length + LauncherStore.pins.length === 0 ? "EMPTY" : "NO MATCH"
                        color: Theme.rust
                    }
                    Txt {
                        text: !Clip.available ? "needs cliphist and wl-clipboard"
                            : Clip.entries.length + LauncherStore.pins.length === 0 ? "copy something and it will show up here"
                            : "nothing in history contains “" + win.term + "”"
                        color: Theme.dust
                    }
                    Item { Layout.fillWidth: true }
                }

                ClipPreview {
                    visible: win.results.length > 0
                    Layout.topMargin: 6
                    entry: win.curClip || win.emptyClip
                }
            }

            // ── Emoji (Classic mode) ──────────────────────
            EmojiPane {
                visible: !win.flight && win.mode === "emoji"
                items: (!win.flight && win.mode === "emoji") ? win.results : []
                sel: win.selIdx
                cat: win.emojiCat
                query: win.term
                onHovered: i => win.sel = i
                onActivated: i => win.activate(win.results[i], false)
                onCatPicked: id => {
                    win.emojiCat = id;
                    input.text = win.prefixes.emoji;
                    input.cursorPosition = input.text.length;
                    win.sel = 0;
                }
            }

            // ── Keys ──────────────────────────────────────
            Item {
                visible: !win.flight || win.flightExpanded
                Layout.fillWidth: true
                implicitHeight: 34

                Chamfer {
                    anchors.fill: parent
                    cutTL: 0
                    cutBR: 9
                    fillColor: Theme.bg
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.steel
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 16

                    Keycap { key: win.mode === "emoji" ? "↑↓←→" : "↑↓"; label: "Select" }
                    Keycap { key: "Enter"; label: win.mode === "clip" ? "Paste" : win.mode === "emoji" ? "Insert" : win.mode === "cmd" ? "Run" : win.mode === "theme" ? "Apply" : "Open" }
                    Keycap { visible: win.mode === "theme"; key: "Bksp"; label: "Back" }
                    Keycap { visible: win.mode === "clip"; key: "Ctrl P"; label: "Pin" }
                    Keycap { visible: win.mode === "clip"; key: "Ctrl D"; label: "Remove" }
                    Keycap { visible: win.mode !== "clip"; key: "Tab"; label: "Mode" }
                    Keycap { key: "Esc"; label: "Close" }

                    Item { Layout.fillWidth: true }

                    Mono {
                        font.pixelSize: 10
                        color: win.flashText !== "" ? Theme.sage : win.mode === "calc" && win.calc.ok ? Theme.brass : Theme.dust
                        text: win.flashText !== "" ? win.flashText
                            : win.mode === "clip" ? (Clip.entries.length + LauncherStore.pins.length) + " ENTRIES"
                            : win.mode === "emoji" ? Emoji.all.length + " EMOJI"
                            : win.mode === "calc" ? (win.calc.ok ? win.calc.text : "")
                            : win.mode === "win" ? ToplevelManager.toplevels.values.length + " WINDOWS"
                            : win.mode === "cmd" ? (win.term === "" ? win.actionDefs.length + " ACTIONS" : "SH -C")
                            : win.mode === "theme" ? Themes.list.length + " THEMES"
                            : Apps.entries.length + " APPS"
                    }
                }
            }
        }
    }
}
