pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import qs.config

// Shell-native Deep Focus Engine (evolved in-place from Dead Signal's Pomodoro singleton).
// Supports three evidence-backed modes:
//   - "ignition": graded 2-5 min micro-start with 1-click promotion to Flowtime or Pomodoro
//   - "pomodoro": structured focus -> short/long break rounds
//   - "flow":     count-up Flowtime with proportional breaks (elapsed / divisor) & gentle effort cue
//
// Zero-polling Hyprland.rawEvent + Wayland IdleMonitor (respectInhibitors: false) drives ACTrain
// attentional feedback, contextual grayscale via scripts/focus-visuals.sh, and an exit-first
// friction overlay with progressive TypeOut overrides and asymmetric delay-to-loosen guardrails.
Singleton {
    id: root

    // Survives Quickshell live reloads so editing QML never drops an active sprint.
    PersistentProperties {
        id: live
        reloadableId: "deadsignalFocusLive"

        property string mode: Config.focusDefaultMode   // "ignition" | "pomodoro" | "flow"
        property string phase: "focus"                  // "focus" | "short" | "long"
        property bool active: false
        property bool running: false
        property bool ended: false
        property int round: 1
        property int rem: 0                             // seconds remaining (countdown modes / breaks)
        property int elapsedSec: 0                      // seconds spent in current focus block
        property double endAt: 0
        property bool flowCueFired: false

        property string currentGoal: ""
        property string activeTaskId: ""
        property real focusScore: 100.0
        property bool driftActive: false
        property double driftStartedAt: 0
        property string driftApp: ""
        property string driftTitle: ""
        property string driftReason: ""                 // "class" | "title" | "meta"
        property string driftKey: ""

        property int overrideCount: 0
        property double overrideUntil: 0
        property string overrideKey: ""
        property int interventionIdx: 0                 // 0 = Pause, 1 = Anchor, 2 = TypeOut
        property bool frictionOpen: false
        property string promptMode: ""                  // "" | "start" | "close" | "offload"
        property string promptInitMode: ""
        property string pendingCloseAction: "break"     // "break" | "stop"
        property bool visualsApplied: false
    }

    // Backward-compatible & engine public aliases.
    property alias mode: live.mode
    property alias phase: live.phase
    property alias active: live.active
    property alias running: live.running
    property alias ended: live.ended
    property alias round: live.round
    property alias rem: live.rem
    property alias elapsedSec: live.elapsedSec
    property alias endAt: live.endAt
    property alias currentGoal: live.currentGoal
    property alias activeTaskId: live.activeTaskId
    property alias focusScore: live.focusScore
    property alias driftActive: live.driftActive
    property alias driftApp: live.driftApp
    property alias driftTitle: live.driftTitle
    property alias driftReason: live.driftReason
    property alias overrideCount: live.overrideCount
    property alias overrideUntil: live.overrideUntil
    property alias interventionIdx: live.interventionIdx
    property alias frictionOpen: live.frictionOpen
    property alias promptMode: live.promptMode
    property alias promptInitMode: live.promptInitMode
    property alias pendingCloseAction: live.pendingCloseAction

    property int tickNo: 0
    property string feedbackPulse: ""                   // "" | "drift" | "reorient" | "flowcue"
    property bool loaded: false

    // Durable configuration & zero-shame logs stored in ~/.local/state/deadsignal/focus.json.
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/deadsignal"

    property var cfg: ({
        mode: Config.focusDefaultMode,
        ignition: Config.focusIgnitionMinutes,
        focus: 25,
        short: 5,
        long: 15,
        rounds: 4,
        auto: true,
        flowBreakDivisor: Config.focusFlowBreakDivisor,
        flowCueMin: Config.focusFlowCueMinutes,
        frictionEnabled: true,
        grayscaleOnDrift: true,
        rotationEnabled: true,
        pool: [true, true, true],
        loosenDelayMin: Config.focusLoosenDelayMinutes
    })

    property string resumeNote: ""
    property string lastGoal: ""
    property var tasks: []                              // [{ id, title, bucket: "today"|"backlog", done, resumeStep, createdAt, doneAt }]
    property var offloads: []                           // [{ id, text, ts, done }]
    property var todayStats: ({ day: "", done: 0, focusSec: 0, comebacks: 0, reorientations: 0, overrides: 0 })
    property var history: []                            // rolling 14 days [{ day, done, focusSec, comebacks }]
    property var pendingLoosens: []                     // [{ key, label, value, applyAt }]

    // Non-persistent runtime tracking for window return & debounce.
    property var lastWorkToplevel: null
    property string lastWorkAddress: ""
    property string lastWorkLabel: "Work"
    property string currentWinClass: ""
    property string currentWinTitle: ""
    property var _pendingDrift: null

    readonly property var interventionNames: ["Pause", "Anchor", "TypeOut"]

    // ── Derived state ─────────────────────────────────────
    readonly property bool lockedIn: live.active && live.running && live.phase === "focus"
    readonly property bool isFlow: live.mode === "flow" && live.phase === "focus"
    readonly property bool isIgnition: live.mode === "ignition" && live.phase === "focus"
    readonly property bool ignitionDone: live.ended && live.mode === "ignition" && live.phase === "focus"
    readonly property bool isIdle: idleMon.isIdle
    readonly property bool overrideActive: (root.tickNo, live.overrideUntil > Date.now())
    readonly property int overrideLeftSec: (root.tickNo, Math.max(0, Math.ceil((live.overrideUntil - Date.now()) / 1000)))

    readonly property int rounds: cfg.rounds
    readonly property bool auto: cfg.auto

    function today() { return Qt.formatDate(new Date(), "yyyy-MM-dd"); }

    readonly property int doneToday: (root.tickNo, todayStats.day === root.today() ? (todayStats.done || 0) : 0)
    readonly property int focusMinToday: (root.tickNo, todayStats.day === root.today() ? Math.round((todayStats.focusSec || 0) / 60) : 0)
    readonly property int comebacksToday: (root.tickNo, todayStats.day === root.today() ? (todayStats.comebacks || 0) : 0)
    readonly property int reorientationsToday: (root.tickNo, todayStats.day === root.today() ? (todayStats.reorientations || 0) : 0)
    readonly property int openOffloadCount: offloads.filter(o => !o.done).length
    readonly property var todayTasks: (tasks || []).filter(t => !t.done && t.bucket === "today")
    readonly property var backlogTasks: (tasks || []).filter(t => !t.done && t.bucket !== "today")
    readonly property var doneTasks: (tasks || []).filter(t => t.done).slice(0, 12)
    readonly property int openTodayCount: todayTasks.length
    readonly property int openBacklogCount: backlogTasks.length
    readonly property var activeTask: {
        const id = live.activeTaskId;
        if (!id) return null;
        const list = root.tasks || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === id) return list[i];
        }
        return null;
    }

    // Rolling 14-day zero-shame comeback count (days with >= 1 block, >= 2m focus, or >= 1 comeback).
    readonly property int daysReturned: {
        const _d = root.tickNo;
        const tDay = root.today();
        const cutoff = Date.now() - 14 * 86400000;
        const seen = {};
        let count = 0;
        if (todayStats.day === tDay && ((todayStats.done || 0) > 0 || (todayStats.focusSec || 0) >= 120 || (todayStats.comebacks || 0) > 0)) {
            seen[tDay] = true;
            count++;
        }
        const h = root.history || [];
        for (let i = 0; i < h.length; i++) {
            const e = h[i];
            if (!e || !e.day || seen[e.day]) continue;
            const dt = Date.parse(e.day + "T12:00:00");
            if (!isNaN(dt) && dt < cutoff) continue;
            if ((e.done || 0) > 0 || (e.focusSec || 0) >= 120 || (e.comebacks || 0) > 0) {
                seen[e.day] = true;
                count++;
            }
        }
        return count;
    }

    readonly property int flowBreakMinutes: {
        const div = Math.max(1, cfg.flowBreakDivisor || 5);
        return Math.max(5, Math.min(25, Math.round(Math.max(60, live.elapsedSec) / 60 / div)));
    }

    readonly property int secsLeft: isFlow ? live.elapsedSec : (live.active ? live.rem : dur(live.phase))

    readonly property real progress: {
        if (live.ended) return 1;
        if (isFlow) {
            const cue = (cfg.flowCueMin || 60) * 60;
            return cue > 0 ? Math.min(1, live.elapsedSec / cue) : Math.min(1, (live.elapsedSec % 3600) / 3600);
        }
        const d = dur(live.phase);
        return d > 0 ? Math.max(0, Math.min(1, 1 - secsLeft / d)) : 0;
    }

    readonly property string shortLabel: {
        if (live.phase !== "focus") return "BRK";
        if (live.mode === "ignition") return "IGN";
        if (live.mode === "flow") return "FLW";
        return "FOC";
    }

    readonly property string stateText: {
        if (ignitionDone) return "Ignited";
        if (live.ended) return "Ready";
        if (live.driftActive && lockedIn) return "Drifting";
        if (overrideActive && lockedIn) return "Pass " + Math.ceil(overrideLeftSec / 60) + "m";
        if (live.running) {
            if (live.phase !== "focus") return "Break";
            if (live.mode === "flow") return "Flowing";
            if (live.mode === "ignition") return "Igniting";
            return "Locked In";
        }
        return live.active ? "Paused" : "Idle";
    }

    readonly property string endsAt: {
        if (!live.running) return "--:--";
        if (isFlow) return "BRK ~" + flowBreakMinutes + "m";
        return (root.tickNo, Qt.formatTime(new Date(live.endAt), "HH:mm"));
    }

    readonly property string nextPhase: live.phase === "focus"
        ? (live.round >= rounds ? "long" : "short")
        : "focus"

    readonly property color tint: {
        if (live.driftActive && lockedIn) return Theme.copper;
        if (live.phase !== "focus") return Theme.brass;
        if (live.mode === "ignition") return Theme.sage;
        return Theme.teal;
    }

    readonly property color ink: live.ended ? Theme.copper
        : (live.driftActive && lockedIn) ? Theme.copper
        : live.running ? tint : Theme.ash

    readonly property int activeIntervention: {
        if (live.overrideCount >= 1) return 2;          // escalate to TypeOut on repeat overrides
        return pickEnabledIntervention(live.interventionIdx);
    }

    readonly property int activeDelaySeconds: live.overrideCount >= 2
        ? Config.focusFrictionDelaySeconds * 2
        : Config.focusFrictionDelaySeconds

    readonly property string activeAffirmation: {
        const list = Config.focusAffirmations || [];
        if (list.length === 0) return "I choose meaningful progress over easy relief";
        return list[(live.overrideCount + live.interventionIdx) % list.length];
    }

    // ── Formatting & helpers ──────────────────────────────
    function fmt(s) {
        s = Math.max(0, Math.floor(s));
        return String(Math.floor(s / 60)).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0");
    }

    function dur(ph) {
        if (ph === "focus") {
            if (live.mode === "ignition") return (cfg.ignition || 3) * 60;
            if (live.mode === "flow") return (cfg.flowCueMin || 60) * 60;
            return (cfg.focus || 25) * 60;
        }
        return (cfg[ph] || 5) * 60;
    }

    function phaseName(ph) {
        if (ph === "focus") {
            if (live.mode === "ignition") return "ignition";
            if (live.mode === "flow") return "flowtime";
            return "focus";
        }
        return ph === "short" ? "short break" : "long break";
    }

    function modeLabel(m) {
        if (m === "ignition") return "Ignition";
        if (m === "flow") return "Flowtime";
        return "Pomodoro";
    }

    function normAddr(a) { return String(a || "").replace(/^0x/i, "").toLowerCase(); }

    function formatWinLabel(cls, title) {
        const c = (cls || "").trim();
        const t = (title || "").trim();
        const shortCls = c ? c.split(".").pop().toUpperCase().slice(0, 12) : "";
        if (shortCls && t) return shortCls + " · " + t.slice(0, 26);
        if (shortCls) return shortCls;
        if (t) return t.slice(0, 26);
        return "Work";
    }

    function pickEnabledIntervention(startIdx) {
        const p = cfg.pool || [true, true, true];
        for (let k = 0; k < 3; k++) {
            const idx = (startIdx + k) % 3;
            if (p[idx]) return idx;
        }
        return 0;
    }

    function triggerPulse(kind) {
        root.feedbackPulse = kind;
        pulseTimer.restart();
    }

    function notify(title, body) {
        Quickshell.execDetached(["notify-send", "-a", "Focus timer", "-i", "alarm-symbolic", title, body]);
    }

    function init() {
        Notifs.setFocusBatching(root.lockedIn);
        if (!live.driftActive) applyVisuals(false, true);
    }

    onLockedInChanged: {
        Notifs.setFocusBatching(root.lockedIn);
        if (root.lockedIn) {
            seedCurrentWindow();
        } else {
            driftDebounceTimer.stop();
            root._pendingDrift = null;
            if (live.driftActive) live.driftActive = false;
            if (live.frictionOpen) live.frictionOpen = false;
            applyVisuals(false);
        }
    }

    // ── Daily stats & zero-shame history ──────────────────
    function ensureToday() {
        const d = root.today();
        if (todayStats.day === d) return;
        if (todayStats.day && ((todayStats.done || 0) > 0 || (todayStats.focusSec || 0) > 0 || (todayStats.comebacks || 0) > 0)) {
            const prev = Object.assign({}, todayStats);
            const nextHist = [prev].concat((root.history || []).filter(h => h.day !== prev.day)).slice(0, 14);
            root.history = nextHist;
        }
        root.todayStats = { day: d, done: 0, focusSec: 0, comebacks: 0, reorientations: 0, overrides: 0 };
    }

    function recordStats(patch) {
        ensureToday();
        const cur = Object.assign({}, root.todayStats);
        if (patch.done) cur.done = (cur.done || 0) + patch.done;
        if (patch.focusSec) cur.focusSec = (cur.focusSec || 0) + patch.focusSec;
        if (patch.comebacks) cur.comebacks = (cur.comebacks || 0) + patch.comebacks;
        if (patch.reorientations) cur.reorientations = (cur.reorientations || 0) + patch.reorientations;
        if (patch.overrides) cur.overrides = (cur.overrides || 0) + patch.overrides;
        root.todayStats = cur;
        if (patch.done) LauncherStore.setFocus({ done: cur.done, day: cur.day });
        save();
    }

    // ── Session lifecycle ─────────────────────────────────
    function openStartPrompt(modeOverride) {
        live.promptInitMode = (modeOverride === "ignition" || modeOverride === "pomodoro" || modeOverride === "flow")
            ? modeOverride : (cfg.mode || Config.focusDefaultMode);
        live.frictionOpen = false;
        live.promptMode = "start";
    }

    function openOffload() {
        live.frictionOpen = false;
        live.promptMode = "offload";
    }

    function toggleOffloadPrompt() {
        if (live.promptMode === "offload") live.promptMode = "";
        else openOffload();
    }

    function closePrompt() {
        live.promptMode = "";
    }

    function startSession(goalText, modeName, taskId) {
        const chosen = (modeName === "ignition" || modeName === "pomodoro" || modeName === "flow")
            ? modeName : (cfg.mode || Config.focusDefaultMode);
        const cleanGoal = (goalText || "").trim();

        live.promptMode = "";
        live.mode = chosen;
        live.phase = "focus";
        live.active = true;
        live.ended = false;
        live.elapsedSec = 0;
        live.flowCueFired = false;
        live.currentGoal = cleanGoal;
        live.activeTaskId = taskId || "";
        live.focusScore = 100.0;
        live.driftActive = false;
        live.driftStartedAt = 0;
        live.overrideCount = 0;
        live.overrideUntil = 0;
        live.overrideKey = "";
        live.frictionOpen = false;

        if (cleanGoal !== "") root.lastGoal = cleanGoal;
        if (cfg.mode !== chosen) {
            root.cfg = Object.assign({}, root.cfg, { mode: chosen });
        }

        if (chosen === "flow") {
            live.rem = 0;
            live.endAt = 0;
            live.running = true;
        } else {
            live.rem = dur("focus");
            live.endAt = Date.now() + live.rem * 1000;
            live.running = true;
        }

        save();
        seedCurrentWindow();
    }

    function promoteFromIgnition(targetMode) {
        const nextMode = targetMode === "pomodoro" ? "pomodoro" : "flow";
        // Credit the completed ignition micro-start seconds.
        if (live.elapsedSec > 0) recordStats({ focusSec: live.elapsedSec });
        const carriedGoal = live.currentGoal;
        const carriedTaskId = live.activeTaskId;
        startSession(carriedGoal, nextMode, carriedTaskId);
    }

    function run() {
        if (!isFlow) live.endAt = Date.now() + live.rem * 1000;
        live.running = true;
        live.ended = false;
    }

    // Start from idle (direct), or resume from paused / ready.
    function start() {
        if (!live.active) {
            const top = root.todayTasks.length > 0 ? root.todayTasks[0] : null;
            if (top) startTask(top.id, cfg.mode || Config.focusDefaultMode);
            else startSession(root.resumeNote || root.lastGoal || "", cfg.mode || Config.focusDefaultMode, "");
            return;
        }
        if (ignitionDone) {
            promoteFromIgnition("flow");
            return;
        }
        run();
    }

    function pause() {
        if (!live.running) return;
        if (!isFlow) live.rem = Math.max(0, Math.ceil((live.endAt - Date.now()) / 1000));
        live.running = false;
    }

    function toggle() { live.running ? pause() : start(); }

    function toggleOrPrompt() {
        if (!live.active) openStartPrompt("");
        else toggle();
    }

    // Phase 4: Ready-to-Resume Closure before ending a focus block.
    function requestClosure(action) {
        const act = action === "stop" ? "stop" : "break";
        if (!live.active || live.phase !== "focus") {
            if (act === "stop") reset();
            else finish(true);
            return;
        }
        if (live.elapsedSec < 20 && !live.ended) {
            // Very brief accidental start: no forced closure modal needed.
            if (act === "stop") reset();
            else finish(true);
            return;
        }
        if (live.running) pause();
        live.pendingCloseAction = act;
        live.frictionOpen = false;
        live.promptMode = "close";
    }

    function commitClosure(nextStep, actionOverride, markTaskDone) {
        const act = actionOverride || live.pendingCloseAction || "break";
        const cleanNote = (nextStep || "").trim();
        if (cleanNote !== "") root.resumeNote = cleanNote;
        live.promptMode = "";

        if (live.activeTaskId !== "") {
            const tid = live.activeTaskId;
            if (markTaskDone) {
                setTaskFields(tid, { done: true, doneAt: Date.now(), resumeStep: "" });
                live.activeTaskId = "";
            } else if (cleanNote !== "") {
                setTaskFields(tid, { resumeStep: cleanNote });
            }
        }

        if (live.phase === "focus" && live.active) {
            const focusedSec = live.elapsedSec;
            const countedBlock = focusedSec >= 60 ? 1 : 0;
            recordStats({ done: countedBlock, focusSec: focusedSec });
        }

        applyVisuals(false);
        live.driftActive = false;
        live.frictionOpen = false;

        if (act === "stop") {
            live.running = false;
            live.ended = false;
            live.active = false;
            live.elapsedSec = 0;
            live.phase = "focus";
            live.rem = dur("focus");
            live.activeTaskId = "";
            save();
            return;
        }

        // Enter restorative break & release held notification digest.
        const isFlowBreak = (live.mode === "flow");
        const breakMin = isFlowBreak ? flowBreakMinutes : (cfg[nextPhase] || 5);
        live.phase = isFlowBreak ? "short" : nextPhase;
        live.rem = breakMin * 60;
        live.elapsedSec = 0;
        live.ended = false;
        live.running = true;
        live.endAt = Date.now() + live.rem * 1000;
        save();
        Notifs.flushDigest("break");
    }

    function skip() {
        if (live.phase === "focus" && live.active && live.elapsedSec >= 60) {
            requestClosure("break");
            return;
        }
        finish(true);
    }

    function reset() {
        live.running = false;
        live.ended = false;
        live.active = false;
        live.elapsedSec = 0;
        live.driftActive = false;
        live.frictionOpen = false;
        live.promptMode = "";
        live.overrideUntil = 0;
        live.overrideKey = "";
        live.phase = "focus";
        live.rem = dur("focus");
        live.activeTaskId = "";
        applyVisuals(false);
    }

    function setMode(m) {
        if (m !== "ignition" && m !== "pomodoro" && m !== "flow") return;
        root.cfg = Object.assign({}, root.cfg, { mode: m });
        if (!live.active || !live.running) {
            live.mode = m;
            live.phase = "focus";
            live.ended = false;
            live.elapsedSec = 0;
            live.rem = m === "flow" ? 0 : dur("focus");
        }
        save();
    }

    function pick(ph) {
        if (ph !== "focus" && ph !== "short" && ph !== "long") return;
        if (ph !== "focus" && live.mode !== "pomodoro") live.mode = "pomodoro";
        live.phase = ph;
        live.rem = dur(ph);
        live.running = false;
        live.ended = false;
    }

    // Move on when a countdown timer completes naturally (or manual skip on breaks).
    function finish(manual) {
        const was = live.phase;

        // Graded Ignition micro-start completes with zero-pressure promotion choice.
        if (was === "focus" && live.mode === "ignition" && !manual) {
            live.running = false;
            live.ended = true;
            live.rem = 0;
            applyVisuals(false);
            notify("Ignition complete", "Keep rolling into Flowtime or 25m — or stop cleanly.");
            return;
        }

        const next = root.nextPhase;
        if (was === "focus" && live.active) {
            const focusedSec = Math.max(live.elapsedSec, manual ? 0 : dur("focus"));
            if (focusedSec >= 60 || !manual) recordStats({ done: 1, focusSec: focusedSec });
        }
        if (was === "long") live.round = 1;
        else if (was !== "focus") live.round += 1;

        live.phase = next;
        live.elapsedSec = 0;
        live.rem = (next === "focus" && live.mode === "flow") ? 0 : dur(next);
        const go = manual ? live.running : root.auto;
        live.running = go;
        live.ended = !manual && !go;
        if (go && !isFlow) live.endAt = Date.now() + live.rem * 1000;

        applyVisuals(false);
        live.driftActive = false;
        live.frictionOpen = false;

        if (was === "focus" && next !== "focus") {
            Notifs.flushDigest("break");
        }

        if (!manual) {
            const n = root.phaseName(next);
            const mins = Math.round(live.rem / 60);
            notify(was === "focus" ? "Focus block complete" : "Break complete",
                (go ? "Now: " : "Next: ") + n + (mins > 0 ? ", " + mins + " min" : "")
                + (go ? "" : ". Log your next step or start from the bar."));
        }
    }

    // ── Today (max 3) & Backlog Task Queue ────────────────
    function setTaskFields(id, patch) {
        root.tasks = (root.tasks || []).map(t => t.id === id ? Object.assign({}, t, patch) : t);
        save();
    }

    function addTask(title, preferredBucket) {
        const clean = (title || "").trim();
        if (!clean) return "";
        const openToday = (root.tasks || []).filter(t => !t.done && t.bucket === "today").length;
        const bucket = preferredBucket === "backlog" ? "backlog" : (openToday < 3 ? "today" : "backlog");
        const id = "t_" + Date.now() + "_" + Math.floor(Math.random() * 1000);
        const item = {
            id: id,
            title: clean,
            bucket: bucket,
            done: false,
            resumeStep: "",
            createdAt: Date.now(),
            doneAt: 0
        };
        root.tasks = (root.tasks || []).concat([item]).slice(-80);
        save();
        return id;
    }

    function startTask(taskId, modeOverride) {
        const list = root.tasks || [];
        let target = null;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === taskId) { target = list[i]; break; }
        }
        if (!target) return false;
        if (target.done) setTaskFields(taskId, { done: false, doneAt: 0 });
        const chosenMode = (modeOverride === "ignition" || modeOverride === "pomodoro" || modeOverride === "flow")
            ? modeOverride : (live.mode || cfg.mode || Config.focusDefaultMode);
        startSession(target.title, chosenMode, target.id);
        return true;
    }

    function tieBreakStart(modeOverride) {
        const chosenMode = (modeOverride === "ignition" || modeOverride === "pomodoro" || modeOverride === "flow")
            ? modeOverride : (live.mode || cfg.mode || Config.focusDefaultMode);
        let pool = root.todayTasks;
        if (pool.length === 0 && root.backlogTasks.length > 0) {
            moveTaskBucket(root.backlogTasks[0].id, "today");
            pool = root.todayTasks;
        }
        if (pool.length === 0) {
            openStartPrompt(chosenMode);
            return false;
        }
        const picked = pool.length === 1
            ? pool[0]
            : pool[Math.floor(Math.random() * pool.length)];
        return startTask(picked.id, chosenMode);
    }

    function toggleTaskDone(taskId) {
        const list = root.tasks || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === taskId) {
                const nextDone = !list[i].done;
                setTaskFields(taskId, { done: nextDone, doneAt: nextDone ? Date.now() : 0 });
                if (nextDone && live.activeTaskId === taskId) live.activeTaskId = "";
                return;
            }
        }
    }

    function moveTaskBucket(taskId, targetBucket) {
        const bucket = targetBucket === "today" ? "today" : "backlog";
        let list = (root.tasks || []).slice();
        if (bucket === "today") {
            const openToday = list.filter(t => !t.done && t.bucket === "today" && t.id !== taskId);
            // Enforce strict 3-slot Today cap by gently parking the 3rd item into Backlog.
            if (openToday.length >= 3) {
                const demoteId = openToday[openToday.length - 1].id;
                list = list.map(t => t.id === demoteId ? Object.assign({}, t, { bucket: "backlog" }) : t);
            }
        }
        root.tasks = list.map(t => t.id === taskId ? Object.assign({}, t, { bucket: bucket, done: false }) : t);
        save();
    }

    function promoteTaskTop(taskId) {
        const list = (root.tasks || []).slice();
        const idx = list.findIndex(t => t.id === taskId);
        if (idx <= 0) return;
        const item = list.splice(idx, 1)[0];
        list.unshift(item);
        root.tasks = list;
        save();
    }

    function removeTask(taskId) {
        if (live.activeTaskId === taskId) live.activeTaskId = "";
        root.tasks = (root.tasks || []).filter(t => t.id !== taskId);
        save();
    }

    function clearDoneTasks() {
        root.tasks = (root.tasks || []).filter(t => !t.done);
        save();
    }

    function promoteOffloadToTask(offloadId) {
        const list = root.offloads || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === offloadId) {
                addTask(list[i].text, "today");
                removeOffload(offloadId);
                return;
            }
        }
    }

    // ── Thought Offload scratchpad ────────────────────────
    function addOffload(text) {
        const clean = (text || "").trim();
        if (!clean) return false;
        const item = {
            id: String(Date.now()) + "_" + Math.floor(Math.random() * 1000),
            text: clean,
            ts: Date.now(),
            done: false
        };
        root.offloads = [item].concat(root.offloads || []).slice(0, 40);
        save();
        return true;
    }

    function toggleOffload(id) {
        root.offloads = (root.offloads || []).map(o => o.id === id ? Object.assign({}, o, { done: !o.done }) : o);
        save();
    }

    function removeOffload(id) {
        root.offloads = (root.offloads || []).filter(o => o.id !== id);
        save();
    }

    function clearDoneOffloads() {
        root.offloads = (root.offloads || []).filter(o => !o.done);
        save();
    }

    function copyText(text) {
        if (!text) return;
        Quickshell.execDetached(Config.copyCommand.concat([text]));
    }

    // ── Duration & Auto settings ──────────────────────────
    // key: "ignition" | "focus" | "short" | "long" | "rounds" | "flowCueMin" | "loosenDelayMin"
    function setDur(key, v) {
        const old = cfg[key];
        if (key === "loosenDelayMin" && v < old && root.lockedIn) {
            // Lowering the loosen delay while locked in goes through the asymmetric guard too.
            queueLoosen(key, "Reduce loosen delay to " + v + "m", v);
            return;
        }
        const patch = {};
        patch[key] = v;
        root.cfg = Object.assign({}, root.cfg, patch);
        if (key === "focus" || key === "short" || key === "long" || key === "rounds") {
            LauncherStore.setFocus(patch);
        }
        if ((key === live.phase || (key === "ignition" && live.mode === "ignition" && live.phase === "focus"))
            && !live.running && live.rem === old * 60) {
            live.rem = v * 60;
        }
        save();
    }

    function setAuto(v) {
        root.cfg = Object.assign({}, root.cfg, { auto: !!v });
        LauncherStore.setFocus({ auto: !!v });
        save();
    }

    // ── Asymmetric Delay-to-Loosen Guardrails ─────────────
    function isGuardTightening(key, value) {
        if (key === "loosenDelayMin") return value >= (cfg.loosenDelayMin || 0);
        return value === true;
    }

    function applyGuardSetting(key, value) {
        if (key === "digestEnabled") {
            Notifs.setDigestEnabled(!!value);
            return;
        }
        if (key.startsWith("pool:")) {
            const idx = parseInt(key.slice(5), 10);
            if (idx >= 0 && idx < 3) {
                const nextPool = (cfg.pool || [true, true, true]).slice();
                nextPool[idx] = !!value;
                // Keep at least one intervention enabled.
                if (!nextPool[0] && !nextPool[1] && !nextPool[2]) nextPool[0] = true;
                root.cfg = Object.assign({}, root.cfg, { pool: nextPool });
                save();
            }
            return;
        }
        const patch = {};
        patch[key] = value;
        root.cfg = Object.assign({}, root.cfg, patch);
        if (key === "grayscaleOnDrift" && !value) applyVisuals(false);
        if (key === "frictionEnabled" && !value) live.frictionOpen = false;
        save();
    }

    function queueLoosen(key, label, value) {
        const baseDelay = Math.max(0, cfg.loosenDelayMin || 0);
        const delayMin = root.lockedIn ? baseDelay : Math.min(baseDelay, 5);
        if (delayMin <= 0) {
            applyGuardSetting(key, value);
            return;
        }
        const applyAt = Date.now() + delayMin * 60000;
        const rest = (root.pendingLoosens || []).filter(p => p.key !== key);
        root.pendingLoosens = rest.concat([{ key: key, label: label, value: value, applyAt: applyAt }]);
        save();
    }

    function requestGuardSetting(key, value, label) {
        if (key.startsWith("pool:") && value === false) {
            const p = cfg.pool || [true, true, true];
            const enabledCount = (p[0] ? 1 : 0) + (p[1] ? 1 : 0) + (p[2] ? 1 : 0);
            if (enabledCount <= 1) return;              // always keep at least one intervention
        }
        if (isGuardTightening(key, value)) {
            cancelPendingLoosen(key);
            applyGuardSetting(key, value);
        } else {
            queueLoosen(key, label || ("Disable " + key), value);
        }
    }

    function cancelPendingLoosen(key) {
        const before = (root.pendingLoosens || []).length;
        const next = (root.pendingLoosens || []).filter(p => p.key !== key);
        if (next.length !== before) {
            root.pendingLoosens = next;
            save();
        }
    }

    function processPendingLoosens() {
        const list = root.pendingLoosens || [];
        if (list.length === 0) return;
        const now = Date.now();
        const due = [];
        const keep = [];
        for (let i = 0; i < list.length; i++) {
            if (now >= list[i].applyAt) due.push(list[i]);
            else keep.push(list[i]);
        }
        if (due.length === 0) return;
        root.pendingLoosens = keep;
        for (let i = 0; i < due.length; i++) {
            applyGuardSetting(due[i].key, due[i].value);
        }
        save();
    }

    function pendingLoosenFor(key) {
        const list = root.pendingLoosens || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].key === key) return list[i];
        }
        return null;
    }

    // ── Zero-Polling Context Sensing & ACTrain Drift Loop ─
    function isOwnOverlay(cls, title) {
        const c = (cls || "").toLowerCase();
        const t = (title || "").toLowerCase();
        if (!c && !t) return true;
        return c.indexOf("quickshell") >= 0 || c.indexOf("deadsignal") >= 0;
    }

    function classifyContext(winClass, winTitle) {
        const c = (winClass || "").toLowerCase();
        const t = (winTitle || "").toLowerCase();

        const meta = Config.focusMetaTinkeringPatterns || [];
        for (let i = 0; i < meta.length; i++) {
            const p = String(meta[i] || "").toLowerCase();
            if (p && (t.indexOf(p) >= 0 || c.indexOf(p) >= 0)) {
                return { match: true, reason: "meta", key: "meta:" + p };
            }
        }
        const classes = Config.focusDistractionClasses || [];
        for (let i = 0; i < classes.length; i++) {
            const p = String(classes[i] || "").toLowerCase();
            if (p && c.indexOf(p) >= 0) {
                return { match: true, reason: "class", key: "cls:" + p };
            }
        }
        const titles = Config.focusDistractionTitles || [];
        for (let i = 0; i < titles.length; i++) {
            const p = String(titles[i] || "").toLowerCase();
            if (p && t.indexOf(p) >= 0) {
                return { match: true, reason: "title", key: "ttl:" + p };
            }
        }
        return { match: false, reason: "", key: "" };
    }

    function seedCurrentWindow() {
        const tl = ToplevelManager.activeToplevel;
        const htl = Hyprland.activeToplevel;
        const cls = tl && tl.appId ? String(tl.appId) : "";
        const title = (tl && tl.title) ? String(tl.title) : (htl && htl.title ? String(htl.title) : "");
        if (cls || title) evaluateContext(cls, title);
    }

    function evaluateContext(winClass, winTitle) {
        const cls = String(winClass || "");
        const title = String(winTitle || "");
        root.currentWinClass = cls;
        root.currentWinTitle = title;

        if (!root.lockedIn) return;
        if (isOwnOverlay(cls, title)) return;

        const res = classifyContext(cls, title);
        if (!res.match) {
            driftDebounceTimer.stop();
            root._pendingDrift = null;

            // Remember this productive window so [Enter] Return to Work restores it immediately.
            const tl = ToplevelManager.activeToplevel;
            if (tl) root.lastWorkToplevel = tl;
            if (Hyprland.activeToplevel && Hyprland.activeToplevel.address) {
                root.lastWorkAddress = String(Hyprland.activeToplevel.address);
            }
            root.lastWorkLabel = formatWinLabel(cls, title);

            if (live.driftActive) reorientBack(false);
            return;
        }

        // Respect an active temporary override pass for this exact distraction signature.
        if (live.overrideUntil > Date.now() && live.overrideKey === res.key) {
            driftDebounceTimer.stop();
            root._pendingDrift = null;
            return;
        }

        if (live.driftActive) {
            live.driftApp = cls || live.driftApp;
            live.driftTitle = title || live.driftTitle;
            live.driftReason = res.reason;
            live.driftKey = res.key;
            return;
        }

        root._pendingDrift = { cls: cls, title: title, reason: res.reason, key: res.key };
        driftDebounceTimer.restart();
    }

    function enterDrift(cls, title, reason, key) {
        if (!root.lockedIn) return;
        live.driftActive = true;
        live.driftStartedAt = Date.now();
        live.driftApp = cls;
        live.driftTitle = title;
        live.driftReason = reason;
        live.driftKey = key;
        live.focusScore = Math.max(0, Math.round((live.focusScore - 2.5) * 10) / 10);
        triggerPulse("drift");

        if (cfg.grayscaleOnDrift) applyVisuals(true);

        if (cfg.frictionEnabled && live.promptMode === "") {
            if (cfg.rotationEnabled) {
                live.interventionIdx = pickEnabledIntervention((live.interventionIdx + 1) % 3);
            } else {
                live.interventionIdx = pickEnabledIntervention(0);
            }
            live.frictionOpen = true;
        }
    }

    function reorientBack(fromOverlay) {
        const hadDrift = live.driftActive || fromOverlay;
        const driftMs = live.driftStartedAt > 0 ? (Date.now() - live.driftStartedAt) : 0;

        driftDebounceTimer.stop();
        root._pendingDrift = null;
        live.driftActive = false;
        live.driftStartedAt = 0;
        live.frictionOpen = false;
        applyVisuals(false);

        if (hadDrift) {
            live.focusScore = Math.min(100, Math.round((live.focusScore + 1.0) * 10) / 10);
            const isComeback = fromOverlay || driftMs >= 30000;
            recordStats({ reorientations: 1, comebacks: isComeback ? 1 : 0 });
            triggerPulse("reorient");
        }
    }

    // Exit-First Primary Action: dismiss friction, clear grayscale, and jump right back to work.
    function returnToWork() {
        reorientBack(true);

        // Prefer activating the exact Wayland Toplevel if it is still alive.
        const all = ToplevelManager.toplevels.values;
        if (root.lastWorkToplevel) {
            for (let i = 0; i < all.length; i++) {
                if (all[i] === root.lastWorkToplevel) {
                    root.lastWorkToplevel.activate();
                    return;
                }
            }
        }
        // Fallback: Hyprland address dispatch.
        if (root.lastWorkAddress !== "") {
            const addr = root.lastWorkAddress.startsWith("0x") ? root.lastWorkAddress : ("0x" + root.lastWorkAddress);
            Hyprland.dispatch(
                Hyprland.usingLua
                    ? ("hl.dsp.focus({ window = 'address:" + addr + "' })")
                    : ("focuswindow address:" + addr)
            );
        }
    }

    // Deliberate override after waiting out the calibrated friction gate.
    function grantOverride() {
        live.overrideCount += 1;
        live.overrideKey = live.driftKey;
        live.overrideUntil = Date.now() + Config.focusOverrideMinutes * 60000;
        live.frictionOpen = false;
        live.driftActive = false;
        live.driftStartedAt = 0;
        applyVisuals(false);
        recordStats({ overrides: 1 });
    }

    function applyVisuals(on, force) {
        const want = !!on && cfg.grayscaleOnDrift;
        if (!want && !live.visualsApplied && !force) return;
        live.visualsApplied = want;
        const script = Quickshell.shellPath("scripts/focus-visuals.sh");
        const modeArg = Hyprland.usingLua ? "lua" : "conf";
        if (want) {
            const shader = Quickshell.shellPath("shaders/grayscale.frag");
            Quickshell.execDetached(["sh", script, "on", shader, modeArg]);
        } else {
            Quickshell.execDetached(["sh", script, "off", modeArg]);
        }
    }

    function statusJson() {
        return JSON.stringify({
            active: live.active,
            running: live.running,
            lockedIn: root.lockedIn,
            mode: live.mode,
            phase: live.phase,
            goal: live.currentGoal,
            resumeNote: root.resumeNote,
            score: Math.round(live.focusScore),
            drift: live.driftActive,
            elapsedSec: live.elapsedSec,
            secsLeft: root.secsLeft,
            heldNotifs: Notifs.heldForDigest
        });
    }

    // ── Native Wayland IdleMonitor (ignores video playback idle inhibitors) ──
    IdleMonitor {
        id: idleMon
        timeout: Config.focusIdleSeconds
        respectInhibitors: false
        enabled: root.lockedIn
    }

    // ── Zero-polling Hyprland socket2 listener ────────────
    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (!root.lockedIn) return;
            if (ev.name === "activewindow") {
                const args = ev.parse(2);
                const cls = String(args[0] || "");
                const title = String(args[1] || "");
                root.evaluateContext(cls, title);
            } else if (ev.name === "windowtitlev2") {
                const args = ev.parse(2);
                const addr = root.normAddr(args[0]);
                const title = String(args[1] || "");
                const activeAddr = Hyprland.activeToplevel ? root.normAddr(Hyprland.activeToplevel.address) : "";
                if (addr && activeAddr && addr === activeAddr) {
                    const cls = (ToplevelManager.activeToplevel && ToplevelManager.activeToplevel.appId)
                        ? String(ToplevelManager.activeToplevel.appId)
                        : root.currentWinClass;
                    root.evaluateContext(cls, title);
                }
            }
        }
    }

    Connections {
        target: ToplevelManager
        function onActiveToplevelChanged() {
            if (!root.lockedIn) return;
            const tl = ToplevelManager.activeToplevel;
            if (!tl) return;
            root.evaluateContext(String(tl.appId || ""), String(tl.title || ""));
        }
    }

    // ── Timers ────────────────────────────────────────────
    Timer {
        id: driftDebounceTimer
        interval: Config.focusDriftDebounceMs
        onTriggered: {
            if (!root.lockedIn || !root._pendingDrift) return;
            const d = root._pendingDrift;
            root._pendingDrift = null;
            // Re-verify we are still on the distracting context before firing friction.
            const check = root.classifyContext(root.currentWinClass, root.currentWinTitle);
            if (check.match) root.enterDrift(d.cls, d.title, check.reason, check.key);
        }
    }

    // ACTrain optimal attentional feedback: -1.3 every 7 s while distracted & active.
    Timer {
        interval: 7000
        repeat: true
        running: live.driftActive && root.lockedIn && !idleMon.isIdle
        onTriggered: {
            live.focusScore = Math.max(0, Math.round((live.focusScore - 1.3) * 10) / 10);
            root.triggerPulse("drift");
        }
    }

    Timer {
        id: pulseTimer
        interval: 1400
        onTriggered: root.feedbackPulse = ""
    }

    // Main 1-second session & pending-loosen clock.
    Timer {
        interval: 1000
        repeat: true
        running: live.active || (root.pendingLoosens && root.pendingLoosens.length > 0)
        onTriggered: {
            root.tickNo++;
            root.processPendingLoosens();

            // Expire temporary override pass and gently re-check active window.
            if (live.overrideUntil > 0 && Date.now() >= live.overrideUntil) {
                live.overrideUntil = 0;
                live.overrideKey = "";
                if (root.lockedIn) root.evaluateContext(root.currentWinClass, root.currentWinTitle);
            }

            if (!live.active || !live.running) return;

            if (live.phase === "focus") {
                if (!idleMon.isIdle) live.elapsedSec += 1;
                if (root.isFlow) {
                    const cueSec = (root.cfg.flowCueMin || 0) * 60;
                    if (cueSec > 0 && !live.flowCueFired && live.elapsedSec >= cueSec) {
                        live.flowCueFired = true;
                        root.triggerPulse("flowcue");
                        root.notify(
                            "Flow ceiling reached (" + root.cfg.flowCueMin + " min)",
                            "~" + root.flowBreakMinutes + " min break ready whenever you hit a good stopping point."
                        );
                    }
                    return;
                }
            }

            live.rem = Math.max(0, Math.ceil((live.endAt - Date.now()) / 1000));
            if (live.rem <= 0) root.finish(false);
        }
    }

    // ── Persistence (~/.local/state/deadsignal/focus.json) ─
    function save() { if (root.loaded) saveTimer.restart(); }

    function migrateFromLauncherStore() {
        const lf = LauncherStore.focus || {};
        root.cfg = Object.assign({}, root.cfg, {
            focus: typeof lf.focus === "number" ? lf.focus : root.cfg.focus,
            short: typeof lf.short === "number" ? lf.short : root.cfg.short,
            long: typeof lf.long === "number" ? lf.long : root.cfg.long,
            rounds: typeof lf.rounds === "number" ? lf.rounds : root.cfg.rounds,
            auto: typeof lf.auto === "boolean" ? lf.auto : root.cfg.auto
        });
        if (lf.day === root.today() && typeof lf.done === "number" && lf.done > 0) {
            root.todayStats = {
                day: lf.day,
                done: lf.done,
                focusSec: lf.done * root.cfg.focus * 60,
                comebacks: 0,
                reorientations: 0,
                overrides: 0
            };
        }
    }

    Process {
        running: true
        command: ["mkdir", "-p", root.stateDir]
        onExited: stateFile.path = root.stateDir + "/focus.json"
    }

    FileView {
        id: stateFile
        onLoaded: {
            try {
                const o = JSON.parse(stateFile.text());
                if (o.cfg && typeof o.cfg === "object") {
                    root.cfg = Object.assign({}, root.cfg, o.cfg);
                    if (!Array.isArray(root.cfg.pool) || root.cfg.pool.length !== 3) {
                        root.cfg.pool = [true, true, true];
                    }
                }
                if (typeof o.resumeNote === "string") root.resumeNote = o.resumeNote;
                if (typeof o.lastGoal === "string") root.lastGoal = o.lastGoal;
                if (Array.isArray(o.tasks)) root.tasks = o.tasks.slice(-80);
                if (Array.isArray(o.offloads)) root.offloads = o.offloads.slice(0, 40);
                if (o.todayStats && typeof o.todayStats === "object") root.todayStats = o.todayStats;
                if (Array.isArray(o.history)) root.history = o.history.slice(0, 14);
                if (Array.isArray(o.pendingLoosens)) root.pendingLoosens = o.pendingLoosens;
            } catch (e) {}
            root.loaded = true;
            root.ensureToday();
            root.processPendingLoosens();
            if (!live.active) {
                live.mode = root.cfg.mode || Config.focusDefaultMode;
                live.rem = root.dur(live.phase);
            }
        }
        onLoadFailed: {
            root.migrateFromLauncherStore();
            root.loaded = true;
            root.ensureToday();
            if (!live.active) {
                live.mode = root.cfg.mode || Config.focusDefaultMode;
                live.rem = root.dur(live.phase);
            }
            root.save();
        }
    }

    Timer {
        id: saveTimer
        interval: 400
        onTriggered: stateFile.setText(JSON.stringify({
            cfg: root.cfg,
            resumeNote: root.resumeNote,
            lastGoal: root.lastGoal,
            tasks: root.tasks,
            offloads: root.offloads,
            todayStats: root.todayStats,
            history: root.history,
            pendingLoosens: root.pendingLoosens
        }))
    }
}
