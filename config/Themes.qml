pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// The colour themes. Each theme is one file in the `themes` folder (dark.json, light.json, …).
// To add yours, copy one of them, give it a new name and change the colours: it shows up in the
// launcher's theme selector. Switch with the launcher (`>` then "Theme selector"), or
//   qs -c deadsignal ipc call theme next        (bind it to Super T)
//   qs -c deadsignal ipc call theme set light
// The choice is remembered in ~/.local/state/deadsignal/theme.json and mirrored to
// /var/lib/deadsignal-greeter/theme.json when writable (set up by scripts/greeter.sh).
Singleton {
    id: root

    readonly property bool isGreeter: Boolean(Quickshell.env("DEADSIGNAL_STATE_DIR"))
    readonly property string greeterStateDir: Quickshell.env("DEADSIGNAL_GREETER_STATE_DIR") || "/var/lib/deadsignal-greeter"
    readonly property string stateDir: Quickshell.env("DEADSIGNAL_STATE_DIR") || ((Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/deadsignal")
    readonly property string dir: Quickshell.shellPath("themes")

    // Every colour a theme sets. `ivory` is the primary text colour, `stage` the backdrop behind
    // the lock screen, the wallpaper picker and the screenshot overlay.
    readonly property var keys: ["stage", "bg", "panel", "steel", "ivory", "ash", "dust",
                                 "copper", "teal", "brass", "sage", "rust"]

    // dark.json is read straight away, so the shell has colours from its first frame and stays
    // usable if the folder cannot be scanned. It is also what a theme falls back on for any colour it leaves out.
    FileView {
        id: darkFile
        path: root.dir + "/dark.json"
        blockLoading: true
    }

    function readJson(text) {
        try { return JSON.parse(text); } catch (e) { return null; }
    }

    function parsePalette(raw, fallbackId) {
        if (!raw || typeof raw !== "object") return null;
        for (let i = 0; i < root.keys.length; i++) {
            if (!/^#[0-9a-fA-F]{6}$/.test(raw[root.keys[i]] || "")) return null;
        }
        const id = typeof raw.id === "string" && raw.id !== "" ? raw.id : fallbackId;
        const t = {
            id: id,
            label: typeof raw.label === "string" && raw.label !== "" ? raw.label : id,
            order: typeof raw.order === "number" ? raw.order : 100
        };
        for (let i = 0; i < root.keys.length; i++) t[root.keys[i]] = raw[root.keys[i]];
        return t;
    }

    function parseState(text) {
        const s = root.readJson(text);
        if (!s || typeof s !== "object") return { id: "dark", palette: null };
        const id = typeof s.id === "string" && s.id !== "" ? s.id : "dark";
        return { id: id, palette: root.parsePalette(s.palette, id) };
    }

    readonly property var fallback: {
        const raw = root.readJson(darkFile.text());
        const t = { id: "dark", label: "Dead Signal · dark", order: 1 };
        for (let i = 0; i < root.keys.length; i++) {
            const k = root.keys[i];
            t[k] = raw && /^#[0-9a-fA-F]{6}$/.test(raw[k] || "") ? raw[k] : "#888888";
        }
        if (raw && raw.label) t.label = raw.label;
        return t;
    }

    // Raw theme files found by the last scan: [{ id, data }].
    property var found: []

    // Ordered by the `order` number in the file (default 100), then by name.
    // `base` (a theme id) names the theme that fills in any colour the file leaves out; default dark.
    readonly property var list: {
        const files = root.found;
        const byId = {};
        files.forEach(f => { byId[f.id] = f.data; });
        const out = [];
        files.forEach(f => {
            const d = f.data;
            const base = byId[d.base] || byId.dark || root.fallback;
            const t = { id: f.id, label: typeof d.label === "string" && d.label !== "" ? d.label : f.id,
                        order: typeof d.order === "number" ? d.order : 100 };
            for (let i = 0; i < root.keys.length; i++) {
                const k = root.keys[i];
                t[k] = /^#[0-9a-fA-F]{6}$/.test(d[k] || "") ? d[k] : (/^#[0-9a-fA-F]{6}$/.test(base[k] || "") ? base[k] : root.fallback[k]);
            }
            out.push(t);
        });
        out.sort((a, b) => a.order - b.order || a.label.localeCompare(b.label));
        return out.length > 0 ? out : [root.fallback];
    }

    property string current: "dark"
    property var savedPalette: null
    property bool stateLoaded: false
    property bool userChanged: false
    property bool initialSynced: false
    property bool savePending: false
    property bool greeterSyncPending: false

    // In the greeter, prefer the synced palette snapshot from theme.json so new, edited, or custom
    // themes work immediately without reinstalling /usr/local/share/deadsignal-greeter.
    // In the desktop shell, prefer live scanned theme files once available so edits reload live.
    readonly property var palette: {
        const snap = (root.savedPalette && root.savedPalette.id === root.current) ? root.savedPalette : null;
        if (root.isGreeter && snap) return snap;
        const match = root.list.find(t => t.id === root.current);
        if (match) return match;
        if (root.found.length === 0 && snap) return snap;
        return root.list.find(t => t.id === "dark") || root.list[0];
    }

    function buildPayload(id) {
        const p = root.list.find(t => t.id === id);
        if (!p) return JSON.stringify({ id: id });
        const snap = { id: p.id, label: p.label, order: p.order };
        for (let i = 0; i < root.keys.length; i++) snap[root.keys[i]] = p[root.keys[i]];
        return JSON.stringify({ id: p.id, palette: snap });
    }

    function syncGreeter(payload) {
        if (root.isGreeter) return;
        if (greeterSync.running) {
            root.greeterSyncPending = true;
            return;
        }
        greeterSync.command = [
            "sh", "-c",
            "f=\"$1\"; [ -w \"$f\" ] && printf '%s' \"$2\" > \"$f\"",
            "_", root.greeterStateDir + "/theme.json", payload
        ];
        greeterSync.running = true;
    }

    function maybeInitialSync() {
        if (root.isGreeter || root.initialSynced || !root.stateLoaded || root.found.length === 0) return;
        root.initialSynced = true;
        root.syncGreeter(root.buildPayload(root.palette.id));
    }

    function set(id) {
        if (!list.some(t => t.id === id)) return;
        root.userChanged = true;
        current = id;
        if (save.running) {
            root.savePending = true;
            return;
        }
        save.running = true;
    }

    function next() {
        const at = list.findIndex(t => t.id === palette.id);
        set(list[(at + 1) % list.length].id);
    }

    // Look at the folder again (the selector does this when it opens, so a new file shows up at once).
    function rescan() { scan.running = true; }

    function parse(text) {
        const out = [];
        text.split("\n").forEach(line => {
            const tab = line.indexOf("\t");
            if (tab < 0) return;
            const d = root.readJson(line.slice(tab + 1));
            if (d && typeof d === "object") out.push({ id: line.slice(0, tab), data: d });
        });
        root.found = out;
        root.maybeInitialSync();
    }

    function loadState(text) {
        const st = root.parseState(text);
        if (!root.userChanged) {
            root.current = st.id;
            root.savedPalette = st.palette;
        }
        root.stateLoaded = true;
        root.maybeInitialSync();
    }

    Component.onCompleted: {
        if (root.isGreeter) root.loadState(file.text());
        scan.running = true;
    }

    Process {
        id: scan
        command: ["sh", Quickshell.shellPath("scripts/themes.sh"), root.dir]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
    }

    FileView {
        id: file
        path: root.stateDir + "/theme.json"
        blockLoading: root.isGreeter
        onLoaded: root.loadState(file.text())
        onLoadFailed: {
            root.stateLoaded = true;
            root.maybeInitialSync();
        }
    }

    Process {
        id: save
        command: ["mkdir", "-p", root.stateDir]
        onExited: {
            const payload = root.buildPayload(root.current);
            file.setText(payload);
            root.syncGreeter(payload);
            if (root.savePending) {
                root.savePending = false;
                save.running = true;
            }
        }
    }

    Process {
        id: greeterSync
        onExited: {
            if (root.greeterSyncPending) {
                root.greeterSyncPending = false;
                root.syncGreeter(root.buildPayload(root.current));
            }
        }
    }
}
