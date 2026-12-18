pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import qs.config

// Night light: drives hyprsunset via scripts/nightlight.sh (live IPC when running,
// auto-spawns daemon when not). Falls back to Config.nightCommand for custom tools
// such as wlsunset or gammastep.
//
// Schedule: "custom" (start → end clock times) or "sun" (local sunset → sunrise, computed
// from Config.weatherLat / weatherLon, no network). The schedule only acts at its edges, so
// toggling by hand overrides it until the next start or end time.
// Temperature and schedule are kept in ~/.local/state/deadsignal/nightlight.json.
Singleton {
    id: root

    property bool on: false
    property int temp: Config.nightTemp
    property string error: ""

    // ── Schedule ──────────────────────────────────────────
    property bool schedEnabled: false
    property string schedMode: "custom"        // "custom" | "sun"
    property int schedStart: 20 * 60           // minutes after midnight
    property int schedEnd: 7 * 60
    property bool schedExpanded: false         // UI only, not saved

    property var lastWanted: null              // last state the schedule asked for
    property bool loaded: false
    property int dayStamp: 0                   // bumped each minute so sun times refresh

    readonly property bool useHyprsunset: Config.nightCommand.length > 0 && Config.nightCommand[0] === "hyprsunset"
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/deadsignal"

    // Today's sun times in local minutes: { rise, set, polar: "" | "day" | "night" }
    readonly property var sun: (root.dayStamp, sunTimes(new Date(), Config.weatherLat, Config.weatherLon))
    readonly property int activeStart: schedMode === "sun" ? sun.set : schedStart
    readonly property int activeEnd: schedMode === "sun" ? sun.rise : schedEnd

    readonly property string scheduleSummary: {
        if (!schedEnabled) return "Off";
        if (schedMode === "sun") {
            if (sun.polar === "day") return "Polar day · stays off";
            if (sun.polar === "night") return "Polar night · stays on";
            return "Sunset " + hhmm(sun.set) + " → sunrise " + hhmm(sun.rise);
        }
        return hhmm(schedStart) + " → " + hhmm(schedEnd);
    }

    function hhmm(m) {
        m = ((Math.round(m) % 1440) + 1440) % 1440;
        return String(Math.floor(m / 60)).padStart(2, "0") + ":" + String(m % 60).padStart(2, "0");
    }

    function duration(a, b) {
        const d = ((b - a) % 1440 + 1440) % 1440;
        return Math.floor(d / 60) + "h " + String(d % 60).padStart(2, "0") + "m";
    }

    // NOAA solar position approximation; returns local minutes after midnight.
    function sunTimes(date, lat, lon) {
        const start = new Date(date.getFullYear(), 0, 0);
        const n = Math.floor((date - start) / 86400000);
        const g = 2 * Math.PI / 365 * (n - 1);
        const eq = 229.18 * (0.000075 + 0.001868 * Math.cos(g) - 0.032077 * Math.sin(g)
                   - 0.014615 * Math.cos(2 * g) - 0.040849 * Math.sin(2 * g));
        const decl = 0.006918 - 0.399912 * Math.cos(g) + 0.070257 * Math.sin(g)
                   - 0.006758 * Math.cos(2 * g) + 0.000907 * Math.sin(2 * g)
                   - 0.002697 * Math.cos(3 * g) + 0.00148 * Math.sin(3 * g);
        const rad = Math.PI / 180;
        const x = Math.cos(90.833 * rad) / (Math.cos(lat * rad) * Math.cos(decl)) - Math.tan(lat * rad) * Math.tan(decl);
        if (x > 1) return { rise: 0, set: 0, polar: "night" };
        if (x < -1) return { rise: 0, set: 0, polar: "day" };
        const ha = Math.acos(x) / rad;
        const tz = -date.getTimezoneOffset();
        return {
            rise: Math.round(720 - 4 * (lon + ha) - eq + tz),
            set: Math.round(720 - 4 * (lon - ha) - eq + tz),
            polar: ""
        };
    }

    function inWindow(now, a, b) {
        if (a === b) return false;
        return a < b ? (now >= a && now < b) : (now >= a || now < b);
    }

    function wantedNow() {
        if (root.schedMode === "sun") {
            if (root.sun.polar === "night") return true;
            if (root.sun.polar === "day") return false;
        }
        const d = new Date();
        const now = d.getHours() * 60 + d.getMinutes();
        return inWindow(now, ((root.activeStart % 1440) + 1440) % 1440, ((root.activeEnd % 1440) + 1440) % 1440);
    }

    // Edge-triggered: only switch when the schedule's own answer changes (or `force`).
    function evaluate(force) {
        if (!root.loaded || !root.schedEnabled) return;
        const w = root.wantedNow();
        if (force || w !== root.lastWanted) {
            root.lastWanted = w;
            if (w !== root.on) root.setOn(w);
        }
    }

    function setSchedule(patch) {
        if (patch.enabled !== undefined) root.schedEnabled = patch.enabled;
        if (patch.mode !== undefined) root.schedMode = patch.mode;
        if (patch.start !== undefined) root.schedStart = ((patch.start % 1440) + 1440) % 1440;
        if (patch.end !== undefined) root.schedEnd = ((patch.end % 1440) + 1440) % 1440;
        root.lastWanted = null;
        root.evaluate(true);
        root.save();
    }

    function setOn(v) {
        root.on = v;
        root.error = "";
        applyTimer.interval = 10;
        applyTimer.restart();
    }

    function setTemp(t) {
        const clamped = Math.max(2500, Math.min(6500, Math.round(t / 100) * 100));
        if (clamped === root.temp) return;
        root.temp = clamped;
        root.save();
        if (root.on) {
            applyTimer.interval = root.useHyprsunset ? 60 : 250;
            applyTimer.restart();
        }
    }

    function applyNow() {
        if (root.useHyprsunset) {
            if (hyprProc.running) {
                pendingApply = true;
                return;
            }
            hyprProc.errOut = "";
            hyprProc.command = root.on
                ? ["sh", Quickshell.shellPath("scripts/nightlight.sh"), "on", String(root.temp)]
                : ["sh", Quickshell.shellPath("scripts/nightlight.sh"), "off"];
            hyprProc.running = true;
        } else {
            customProc.running = false;
            if (root.on) customKick.restart();
        }
    }

    property bool pendingApply: false

    // ── Persistence ───────────────────────────────────────
    function save() { if (root.loaded) saveTimer.restart() }

    Process {
        running: true
        command: ["mkdir", "-p", root.stateDir]
        onExited: stateFile.path = root.stateDir + "/nightlight.json"
    }

    FileView {
        id: stateFile
        onLoaded: {
            try {
                const o = JSON.parse(stateFile.text());
                if (typeof o.temp === "number") root.temp = Math.max(2500, Math.min(6500, o.temp));
                const s = o.schedule || {};
                if (typeof s.enabled === "boolean") root.schedEnabled = s.enabled;
                if (s.mode === "custom" || s.mode === "sun") root.schedMode = s.mode;
                if (typeof s.start === "number") root.schedStart = s.start;
                if (typeof s.end === "number") root.schedEnd = s.end;
            } catch (e) {}
            root.loaded = true;
            root.evaluate(true);
        }
        onLoadFailed: {
            root.loaded = true;
            root.evaluate(true);
        }
    }

    Timer {
        id: saveTimer
        interval: 400
        onTriggered: stateFile.setText(JSON.stringify({
            temp: root.temp,
            schedule: { enabled: root.schedEnabled, mode: root.schedMode, start: root.schedStart, end: root.schedEnd }
        }))
    }

    // Check the schedule every 30 s (also catches resume from suspend).
    Timer {
        interval: 30000
        repeat: true
        running: root.loaded
        onTriggered: {
            root.dayStamp++;
            root.evaluate(false);
        }
    }

    Timer {
        id: applyTimer
        interval: 60
        onTriggered: root.applyNow()
    }

    Process {
        id: hyprProc
        property string errOut: ""
        stderr: StdioCollector {
            onStreamFinished: hyprProc.errOut = text.trim()
        }
        onExited: code => {
            if (code !== 0) {
                root.error = hyprProc.errOut !== "" ? hyprProc.errOut : "hyprsunset failed";
                console.warn("[nightlight]", root.error);
            } else {
                root.error = "";
            }
            if (root.pendingApply) {
                root.pendingApply = false;
                root.applyNow();
            }
        }
    }

    // Fallback path when Config.nightCommand is customized to another tool (e.g. wlsunset).
    Timer { id: customKick; interval: 150; onTriggered: customProc.running = root.on }
    Process {
        id: customProc
        command: Config.nightCommand.map(a => a.split("{temp}").join(String(root.temp)))
    }
}
