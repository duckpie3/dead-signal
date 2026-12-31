pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import qs.config

// Wallpaper list, disk thumbnail cache, the picker's open state, and applying a wallpaper.
// The applied wallpaper is remembered in ~/.local/state/deadsignal/wallpaper.json
// and set again when the shell starts (Config.wallpaperRestore).
Singleton {
    id: root

    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/deadsignal"
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/deadsignal/wallpapers"

    property bool open: false
    property bool scanning: false
    property bool generatingThumbs: false
    property var items: []                 // { path, name, bytes, res }
    property var thumbs: ({})              // path -> cached thumbnail absolute path
    property string current: ""            // path of the wallpaper that is set
    property string fit: "fill"            // fill | fit | tile

    property bool applyRandomWhenScanned: false
    property bool thumbsRescanPending: false
    property var pendingThumbs: ({})

    function toggle() { open ? hide() : show(); }
    function show() { root.open = true; root.scan(); }
    function hide() { root.open = false; }

    function scan() {
        if (scanner.running) return;
        root.scanning = true;
        scanner.running = true;
    }

    // Set a random wallpaper without opening the picker.
    function applyRandom() {
        root.applyRandomWhenScanned = true;
        root.scan();
    }

    // "/home/me/a b#.png" -> a file:// URL that survives spaces and '#'.
    function url(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    // Returns a file:// URL to the cached thumbnail for `path`, or "" if not yet generated.
    function thumbUrl(path) {
        if (!path) return "";
        const t = root.thumbs[path];
        return t ? root.url(t) : "";
    }

    function sizeText(bytes) {
        if (bytes >= 1048576) return (bytes / 1048576).toFixed(1) + " MB";
        return Math.max(1, Math.round(bytes / 1024)) + " KB";
    }

    function itemsEqual(a, b) {
        if (a.length !== b.length) return false;
        for (let i = 0; i < a.length; i++) {
            if (a[i].path !== b[i].path || a[i].bytes !== b[i].bytes || a[i].res !== b[i].res)
                return false;
        }
        return true;
    }

    function mapsEqual(a, b) {
        const ak = Object.keys(a);
        const bk = Object.keys(b);
        if (ak.length !== bk.length) return false;
        for (let i = 0; i < ak.length; i++) {
            const k = ak[i];
            if (a[k] !== b[k]) return false;
        }
        return true;
    }

    function parse(text) {
        const out = [];
        const nextThumbs = {};
        let missing = 0;
        const lines = text.split("\n");
        for (let i = 0; i < lines.length; i++) {
            if (lines[i] === "") continue;
            const p = lines[i].split("\t");
            const path = p[0];
            const dim = (p[2] || "").trim().split(" ");
            const thumb = (p[3] || "").trim();
            out.push({
                path: path,
                name: path.split("/").pop(),
                bytes: Number(p[1]) || 0,
                res: dim.length === 2 ? dim[0] + "×" + dim[1] : ""
            });
            if (thumb !== "") {
                nextThumbs[path] = thumb;
            } else if (root.pendingThumbs[path]) {
                nextThumbs[path] = root.pendingThumbs[path];
            } else if (thumbGen.running && root.thumbs[path]) {
                nextThumbs[path] = root.thumbs[path];
            } else {
                missing++;
            }
        }

        if (missing > 0) {
            if (thumbGen.running) root.thumbsRescanPending = true;
            else root.startThumbGen();
        }

        if (!root.mapsEqual(root.thumbs, nextThumbs))
            root.thumbs = nextThumbs;
        if (!root.itemsEqual(root.items, out))
            root.items = out;

        root.scanning = false;

        if (root.applyRandomWhenScanned) {
            root.applyRandomWhenScanned = false;
            if (out.length > 0)
                root.apply(out[Math.floor(Math.random() * out.length)].path, root.fit);
        }
    }

    function startThumbGen() {
        if (thumbGen.running) return;
        root.thumbsRescanPending = false;
        root.generatingThumbs = true;
        thumbGen.command = [
            "sh", Quickshell.shellPath("scripts/wallpapers.sh"),
            "thumbs", Config.wallpaperDir, root.cacheDir, root.current
        ];
        thumbGen.running = true;
    }

    function onThumbReady(line) {
        const tab = line.indexOf("\t");
        if (tab <= 0) return;
        const path = line.slice(0, tab);
        const thumb = line.slice(tab + 1).trim();
        if (path === "" || thumb === "") return;
        root.pendingThumbs[path] = thumb;
        if (!thumbFlush.running) thumbFlush.start();
    }

    function flushThumbs() {
        const keys = Object.keys(root.pendingThumbs);
        if (keys.length === 0) return;
        const merged = Object.assign({}, root.thumbs, root.pendingThumbs);
        root.pendingThumbs = {};
        root.thumbs = merged;
    }

    // Runs Config.wallpaperCommand with {file} and {fit} filled in. The command may also be a list of
    // commands (for hyprpaper before 0.8: preload, then wallpaper); they run one after another.
    // Output and errors from the command are written to the Quickshell log.
    property var queue: []

    function run(path, fit) {
        const fitName = Config.wallpaperFitNames[fit] || fit;
        const fill = a => a.split("{file}").join(path).split("{fit}").join(fitName);
        const c = Config.wallpaperCommand;
        const cmds = Array.isArray(c[0]) ? c : [c];
        root.queue = cmds.map(cmd => cmd.map(fill));
        root.next();
    }

    function next() {
        if (runner.running || root.queue.length === 0) return;
        const q = root.queue.slice();
        const cmd = q.shift();
        root.queue = q;
        console.log("wallpaper: " + cmd.join(" "));
        runner.command = cmd;
        runner.running = true;
    }

    function apply(path, fit) {
        root.current = path;
        root.fit = fit;
        root.run(path, fit);
        mkdir.running = true;
    }

    // Pre-scan and warm the thumbnail cache shortly after shell boot so the first open is instant.
    Timer {
        id: warmup
        interval: 400
        running: true
        repeat: false
        onTriggered: if (root.items.length === 0 && !scanner.running) root.scan()
    }

    Timer {
        id: thumbFlush
        interval: 40
        repeat: false
        onTriggered: root.flushThumbs()
    }

    Process {
        id: runner
        stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") console.log("wallpaper: " + text.trim()) }
        stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("wallpaper: " + text.trim()) }
        onExited: (code, status) => {
            if (code !== 0) console.warn("wallpaper: command exited with code " + code);
            root.next();
        }
    }

    Process {
        id: scanner
        command: ["sh", Quickshell.shellPath("scripts/wallpapers.sh"), "scan", Config.wallpaperDir, root.cacheDir]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
        onExited: (code, status) => {
            if (root.scanning) root.scanning = false;
        }
    }

    Process {
        id: thumbGen
        stdout: SplitParser {
            onRead: line => root.onThumbReady(line)
        }
        onExited: (code, status) => {
            thumbFlush.stop();
            root.flushThumbs();
            root.generatingThumbs = false;
            if (root.thumbsRescanPending) {
                root.thumbsRescanPending = false;
                let hasMissing = false;
                for (let i = 0; i < root.items.length; i++) {
                    if (!root.thumbs[root.items[i].path]) { hasMissing = true; break; }
                }
                if (hasMissing) root.startThumbGen();
            }
        }
    }

    FileView {
        id: file
        path: root.stateDir + "/wallpaper.json"
        onLoaded: {
            try {
                const s = JSON.parse(file.text());
                if (typeof s.file === "string" && s.file !== "") {
                    root.current = s.file;
                    root.fit = s.fit || "fill";
                    if (Config.wallpaperRestore)
                        restore.start();
                }
            } catch (e) {}
        }
    }

    // Give swww-daemon / hyprpaper a moment to come up after login.
    Timer {
        id: restore
        interval: 1500
        onTriggered: root.run(root.current, root.fit)
    }

    Process {
        id: mkdir
        command: ["mkdir", "-p", root.stateDir]
        onExited: {
            file.setText(JSON.stringify({ file: root.current, fit: root.fit }));
            root.syncGreeter(root.current);
        }
    }

    property bool greeterSyncPending: false

    function syncGreeter(path) {
        if (Boolean(Quickshell.env("DEADSIGNAL_STATE_DIR")) || !path) return;
        if (greeterSync.running) {
            root.greeterSyncPending = true;
            return;
        }
        greeterSync.command = [
            "sh", "-c",
            "src=\"$1\"; dst=\"$2\"; [ -f \"$src\" ] && [ -w \"$dst\" ] && cat \"$src\" > \"$dst\"",
            "_", path, "/var/lib/deadsignal-greeter/wallpaper"
        ];
        greeterSync.running = true;
    }

    Process {
        id: greeterSync
        onExited: {
            if (root.greeterSyncPending) {
                root.greeterSyncPending = false;
                root.syncGreeter(root.current);
            }
        }
    }
}
