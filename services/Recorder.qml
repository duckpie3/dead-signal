pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import qs.config

// Screen video recorder backed by wf-recorder or wl-screenrec via scripts/record.sh.
// Works with CaptureWindow for Region / Screen / Window framing, or directly via IPC toggle.
Singleton {
    id: root

    property bool recording: false
    property bool stopping: false
    property bool discarding: false
    property int elapsed: 0

    // "none" | "system" | "mic"
    property string audioMode: Config.recordAudio
    property string file: ""
    property string label: ""
    property string monitorName: ""
    property string geom: ""
    property int recW: 0
    property int recH: 0
    property string lastErr: ""

    readonly property string dir: Quickshell.env("HOME") ? expand(Config.recordingDir) : "/tmp"
    readonly property string workDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/deadsignal-rec"
    readonly property string pidFile: workDir + "/pid"

    function expand(p) { return p.startsWith("~/") ? Quickshell.env("HOME") + p.slice(1) : p }
    function two(n) { return String(n).padStart(2, "0") }

    function nextPath() {
        const d = new Date();
        return root.dir + "/" + d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate())
            + "_" + two(d.getHours()) + "-" + two(d.getMinutes()) + "-" + two(d.getSeconds()) + ".mp4";
    }

    function fmt(secs) {
        const s = Math.max(0, Math.floor(secs));
        const h = Math.floor(s / 3600);
        const m = Math.floor((s % 3600) / 60);
        const r = s % 60;
        return h > 0 ? (h + ":" + two(m) + ":" + two(r)) : (two(m) + ":" + two(r));
    }

    function sizeText(bytes) {
        if (!bytes || bytes <= 0) return "";
        if (bytes >= 1073741824) return (bytes / 1073741824).toFixed(2) + " GB";
        if (bytes >= 1048576) return (bytes / 1048576).toFixed(1) + " MB";
        return Math.max(1, Math.round(bytes / 1024)) + " KB";
    }

    function audioLabel(m) {
        return m === "system" ? "System" : m === "mic" ? "Mic" : "Muted";
    }

    function audioShort(m) {
        return m === "system" ? "Sys" : m === "mic" ? "Mic" : "Off";
    }

    function setAudio(m) {
        if (m === "none" || m === "system" || m === "mic") root.audioMode = m;
    }

    function cycleAudio() {
        const order = ["system", "mic", "none"];
        const i = order.indexOf(root.audioMode);
        root.audioMode = order[(i + 1) % order.length];
    }

    // Open the CaptureWindow framing overlay in record mode ("region" | "screen" | "window").
    function pick(mode) {
        if (root.recording || root.stopping) {
            root.stop();
            return;
        }
        Capture.record(mode || "region");
    }

    // One-keystroke toggle: immediately starts full-screen recording on the focused monitor, or stops.
    function toggle() {
        if (root.recording) { root.stop(); return; }
        if (root.stopping) return;
        LauncherState.hideImmediate();
        const mon = Hyprland.focusedMonitor;
        const monName = mon ? mon.name : "";
        const w = mon ? Math.round(mon.width) : 0;
        const h = mon ? Math.round(mon.height) : 0;
        root.start(monName, "", w, h, "Screen");
    }

    // Start recording with monitor name and optional global logical geometry "x,y WxH".
    function start(monitorName, geom, w, h, label) {
        if (root.recording || root.stopping) return;
        Capture.closeToast();
        root.file = root.nextPath();
        root.monitorName = monitorName || "";
        root.geom = geom || "";
        root.recW = w || 0;
        root.recH = h || 0;
        root.label = label || "Screen";
        root.elapsed = 0;
        root.discarding = false;
        root.lastErr = "";
        root.recording = true;
        startDelay.restart();
    }

    function stop() {
        if (!root.recording || root.stopping) return;
        root.stopping = true;
        root.discarding = false;
        if (startDelay.running) {
            startDelay.stop();
            root.recording = false;
            root.stopping = false;
            return;
        }
        stopper.running = true;
    }

    function discard() {
        if (!root.recording || root.stopping) return;
        root.stopping = true;
        root.discarding = true;
        if (startDelay.running) {
            startDelay.stop();
            root.recording = false;
            root.stopping = false;
            root.discarding = false;
            return;
        }
        stopper.running = true;
    }

    function openFolder() { Quickshell.execDetached(["xdg-open", root.dir]) }

    // ── Timers & Processes ────────────────────────────────
    // Short grace period so the capture overlay or launcher is completely unmapped before frame 0.
    Timer {
        id: startDelay
        interval: 220
        onTriggered: {
            recProc.command = [
                "sh", Quickshell.shellPath("scripts/record.sh"),
                Config.recordBackend,
                root.file,
                root.pidFile,
                root.monitorName,
                root.geom,
                root.audioMode,
                String(Config.recordFps)
            ];
            recProc.running = true;
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.recording && !root.stopping && !startDelay.running
        onTriggered: root.elapsed += 1
    }

    Process {
        id: recProc
        stderr: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n").filter(l => l.trim() !== "");
                if (lines.length > 0) root.lastErr = lines[lines.length - 1].trim();
            }
        }
        onExited: code => {
            const wasDiscarding = root.discarding;
            const outFile = root.file;
            const secs = root.elapsed;
            const lbl = root.label;
            const w = root.recW;
            const h = root.recH;

            root.recording = false;
            root.stopping = false;
            root.discarding = false;

            if (wasDiscarding) {
                if (outFile !== "") Quickshell.execDetached(["rm", "-f", outFile]);
                return;
            }

            // Inspect output file and generate a preview thumbnail for the toast.
            const thumb = root.workDir + "/thumb-" + Date.now() + ".png";
            finalizer.outFile = outFile;
            finalizer.thumbFile = thumb;
            finalizer.secs = secs;
            finalizer.lbl = lbl;
            finalizer.recW = w;
            finalizer.recH = h;
            finalizer.command = ["sh", "-c",
                'f="$1"; t="$2"; w="$3"; rm -f "$w"/thumb-*.png; ' +
                'if [ ! -s "$f" ]; then exit 2; fi; ' +
                'sz=$(stat -c %s "$f" 2>/dev/null || echo 0); ' +
                'if command -v ffmpeg >/dev/null 2>&1; then ' +
                '  ffmpeg -y -loglevel error -ss 0.2 -i "$f" -frames:v 1 "$t" 2>/dev/null || ' +
                '  ffmpeg -y -loglevel error -i "$f" -frames:v 1 "$t" 2>/dev/null || true; ' +
                'fi; ' +
                'if [ -s "$t" ]; then printf "%s\t%s\n" "$sz" "$t"; else printf "%s\t\n" "$sz"; fi',
                "sh", outFile, thumb, root.workDir
            ];
            finalizer.running = true;
        }
    }

    // Send SIGINT so wf-recorder / wl-screenrec finalizes the MP4 cleanly.
    Process {
        id: stopper
        command: ["sh", "-c",
            'p="$1"; if [ -f "$p" ]; then pid=$(cat "$p"); kill -INT "$pid" 2>/dev/null || true; fi',
            "sh", root.pidFile
        ]
    }

    Process {
        id: finalizer
        property string outFile: ""
        property string thumbFile: ""
        property int secs: 0
        property string lbl: ""
        property int recW: 0
        property int recH: 0
        property string outLine: ""

        stdout: StdioCollector {
            onStreamFinished: finalizer.outLine = text.trim()
        }
        onExited: code => {
            if (code !== 0) {
                const msg = root.lastErr !== "" ? root.lastErr
                    : "Install wf-recorder (sudo pacman -S wf-recorder) or wl-screenrec";
                Capture.failed("Recording failed", msg);
                return;
            }
            const parts = finalizer.outLine.split("\t");
            const bytes = parseInt(parts[0], 10) || 0;
            const thumb = parts.length > 1 ? parts[1] : "";
            const name = finalizer.outFile.slice(finalizer.outFile.lastIndexOf("/") + 1);
            Capture.showToast({
                kind: "video",
                title: finalizer.lbl + " recorded",
                file: finalizer.outFile,
                thumb: thumb,
                name: name,
                w: finalizer.recW,
                h: finalizer.recH,
                duration: root.fmt(finalizer.secs),
                size: root.sizeText(bytes)
            });
        }
    }
}
