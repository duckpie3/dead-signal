pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd
import QtQuick
import qs.config

// Login screen state machine and the greetd conversation. Same phases as the lock screen:
//   boot -> idle -> typing -> checking -> granted -> opening -> (session starts)
//                                      \-> denied -> typing
//                                                 \-> lockout (every Config.lockoutAfter-th failure) -> typing
// "opening" is the moment the greeter hands over: one line wipes the screen clear, then greetd starts
// the chosen session. For a trial run from a normal session set DEADSIGNAL_GREETER_DEMO=1: the password is
// `signal`, nothing is started, power buttons only log, and Ctrl+Q quits.
Singleton {
    id: root

    readonly property bool demo: Quickshell.env("DEADSIGNAL_GREETER_DEMO") === "1"
    readonly property string demoPassword: "signal"

    property string phase: "boot"
    property string pw: ""
    property int fails: 0
    property bool caps: false
    property bool fade: false
    property bool wipe: false              // the wipe that clears the screen has started
    property double lockUntil: 0
    property real lockLeft: 0
    readonly property real lockTotal: Config.lockoutSeconds * 1000

    property string host: ""
    property string pconf: ""              // "", reboot, shutdown (asked), reboot!, shutdown! (confirmed)

    property var users: []                 // [{ name, full }]
    property int userIndex: 0
    property var sessions: []              // [{ name, exec, env }]
    property int sessionIndex: 0
    property var remembered: ({ user: "", sessions: {} })
    property bool touched: false           // the person chose something, so stop applying the remembered choice

    readonly property var user: users[userIndex] || { name: "", full: "" }
    readonly property var session: sessions[sessionIndex] || { name: "", exec: [], env: [] }
    readonly property bool typing: phase === "idle" || phase === "typing"

    property bool scanDone: false
    property int verdict: 0                // 0 waiting, 1 accepted, -1 refused
    property bool answered: false          // the password has been given to greetd for this attempt

    // ── Choosing ──────────────────────────────────────────
    function pickUser(i) {
        if (!root.typing || i < 0 || i >= root.users.length || i === root.userIndex) return;
        root.touched = true;
        root.userIndex = i;
        root.pw = "";
        root.phase = "idle";
        root.pconf = "";
        root.applySession();
    }
    function nextUser() { if (root.users.length > 1) root.pickUser((root.userIndex + 1) % root.users.length); }

    function pickSession(i) {
        if (!root.typing || i < 0 || i >= root.sessions.length) return;
        root.touched = true;
        root.sessionIndex = i;
    }
    function nextSession() { if (root.sessions.length > 1) root.pickSession((root.sessionIndex + 1) % root.sessions.length); }

    // The session this account used last time, else the first one.
    function applySession() {
        const want = (root.remembered.sessions || {})[root.user.name];
        const at = root.sessions.findIndex(s => s.name === want);
        root.sessionIndex = at >= 0 ? at : 0;
    }

    function restore() {
        if (root.touched) return;
        const at = root.users.findIndex(u => u.name === root.remembered.user);
        root.userIndex = at >= 0 ? at : 0;
        root.applySession();
    }

    // ── Typing ────────────────────────────────────────────
    function wake() { if (root.phase === "idle") root.phase = "typing"; }

    function type(ch) {
        if (!root.typing) return;
        root.fade = false;
        root.pw = (root.pw + ch).slice(0, 128);
        root.phase = "typing";
    }

    function backspace() {
        if (!root.typing) return;
        root.fade = false;
        root.pw = root.pw.slice(0, -1);
        root.phase = "typing";
    }

    function clear() {
        if (!root.typing) return;
        root.pw = "";
        root.phase = "idle";
    }

    // ── Signing in ────────────────────────────────────────
    function submit() {
        if (!root.typing || root.pw.length === 0 || root.user.name === "") return;
        root.scanDone = false;
        root.verdict = 0;
        root.answered = false;
        root.pconf = "";
        root.phase = "checking";
        scanTimer.restart();
        if (root.demo) {
            root.verdict = root.pw === root.demoPassword ? 1 : -1;
            root.settle();
            return;
        }
        if (Quickshell.env("GREETD_SOCK") === "") {
            console.warn("[greeter] GREETD_SOCK is not set: this is not running under greetd");
            root.verdict = -1;
            root.settle();
            return;
        }
        if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession();
        Greetd.createSession(root.user.name);
    }

    // Runs once the scan animation has finished AND greetd has answered.
    function settle() {
        if (root.phase !== "checking" || !root.scanDone || root.verdict === 0) return;
        if (root.verdict > 0) {
            root.phase = "granted";
            grantTimer.restart();
        } else {
            root.fails += 1;
            root.phase = "denied";
            denyTimer.restart();
        }
    }

    function launch() {
        root.save();
        if (root.demo) {
            console.log("[greeter] demo: would start", root.session.name, JSON.stringify(root.session.exec));
            Qt.quit();
            return;
        }
        Greetd.launch(root.session.exec, root.session.env, true);
    }

    Timer { id: scanTimer; interval: 460; onTriggered: { root.scanDone = true; root.settle(); } }
    Timer { id: bootTimer; interval: 950; running: true; onTriggered: if (root.phase === "boot") root.phase = "idle" }
    // Granted holds for a moment, then the wipe starts. When it has cleared the screen, the session starts.
    Timer {
        id: grantTimer
        interval: 900
        onTriggered: {
            root.phase = "opening";
            root.wipe = true;
            launchTimer.restart();
        }
    }
    Timer { id: launchTimer; interval: Theme.reduceMotion ? 50 : 1000; onTriggered: root.launch() }
    Timer {
        id: denyTimer
        interval: 800
        onTriggered: {
            root.pw = "";
            if (root.fails % Config.lockoutAfter === 0) {
                root.lockUntil = Date.now() + root.lockTotal;
                root.lockLeft = root.lockTotal;
                root.phase = "lockout";
            } else {
                root.fade = true;
                root.phase = "typing";
            }
        }
    }
    Timer {
        interval: 250
        repeat: true
        running: root.phase === "lockout"
        onTriggered: {
            root.lockLeft = Math.max(0, root.lockUntil - Date.now());
            if (root.lockLeft <= 0) {
                root.fade = true;
                root.phase = "typing";
            }
        }
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (root.phase !== "checking") return;
            if (!responseRequired) return;
            if (!root.answered) {
                root.answered = true;
                Greetd.respond(root.pw);
            } else {
                // A second question (a code, a fingerprint): this screen only knows passwords.
                console.warn("[greeter] extra prompt refused:", message);
                Greetd.cancelSession();
                root.verdict = -1;
                root.settle();
            }
        }
        function onAuthFailure(message) {
            root.verdict = -1;
            root.settle();
        }
        function onReadyToLaunch() {
            root.verdict = 1;
            root.settle();
        }
        function onError(error) {
            console.warn("[greeter] greetd error:", error);
            if (root.phase === "checking") {
                root.verdict = -1;
                root.settle();
            }
        }
    }

    // ── Power ─────────────────────────────────────────────
    // First click asks, a second click within 3 s does it.
    function power(kind) {
        if (!root.typing) return;
        if (root.pconf === kind) {
            root.pconf = kind + "!";
            powerTimer.kind = kind;
            powerTimer.restart();
        } else if (root.pconf === "") {
            root.pconf = kind;
            askTimer.restart();
        }
    }
    Timer { id: askTimer; interval: 3000; onTriggered: if (root.pconf === "reboot" || root.pconf === "shutdown") root.pconf = "" }
    Timer {
        id: powerTimer
        property string kind: ""
        interval: 900
        onTriggered: {
            if (root.demo) {
                console.log("[greeter] demo: would", powerTimer.kind);
                root.pconf = "";
                return;
            }
            Quickshell.execDetached(powerTimer.kind === "reboot" ? Config.rebootCommand : Config.shutdownCommand);
        }
    }

    // The oscilloscope follows this screen.
    Binding { target: LockTrace; property: "phase"; value: root.phase }
    Binding { target: LockTrace; property: "running"; value: true }

    // ── Reading the machine ───────────────────────────────
    FileView {
        path: "/etc/hostname"
        onLoaded: root.host = text().trim()
    }

    Process {
        id: usersProc
        running: true
        command: ["sh", Quickshell.shellPath("scripts/users.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                text.split("\n").forEach(line => {
                    const t = line.split("\t");
                    if (t[0] !== "") out.push({ name: t[0], full: t[1] || "" });
                });
                const only = Config.greeterUsers;
                root.users = only.length > 0 ? out.filter(u => only.indexOf(u.name) >= 0) : out;
                root.restore();
            }
        }
    }

    Process {
        id: sessionsProc
        running: true
        command: ["sh", Quickshell.shellPath("scripts/sessions.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                text.split("\n").forEach(line => {
                    const t = line.split("\t");
                    if (t[0] === "" || !t[1]) return;
                    const env = ["XDG_SESSION_TYPE=wayland"];
                    if (t[2]) {
                        env.push("XDG_CURRENT_DESKTOP=" + t[2]);
                        env.push("XDG_SESSION_DESKTOP=" + t[2].split(":")[0]);
                    }
                    out.push({ name: t[0], exec: t[1].split(/\s+/).filter(x => x !== ""), env: env });
                });
                if (out.length === 0)
                    out.push({ name: Config.greeterFallbackSession[0], exec: Config.greeterFallbackSession, env: ["XDG_SESSION_TYPE=wayland"] });
                if (Config.greeterTty)
                    out.push({ name: "TTY", exec: ["sh", "-c", "exec \"$SHELL\" -l"], env: [] });
                root.sessions = out;
                root.applySession();
            }
        }
    }

    // Last account and the session each account used, kept next to the theme (see Themes.stateDir).
    FileView {
        id: lastFile
        path: Themes.stateDir + "/greeter.json"
        onLoaded: {
            try {
                const s = JSON.parse(lastFile.text());
                root.remembered = { user: typeof s.user === "string" ? s.user : "", sessions: s.sessions || {} };
                root.restore();
            } catch (e) {}
        }
    }

    function save() {
        const s = root.remembered.sessions || {};
        s[root.user.name] = root.session.name;
        root.remembered = { user: root.user.name, sessions: s };
        mkdir.running = true;
    }

    Process {
        id: mkdir
        command: ["mkdir", "-p", Themes.stateDir]
        onExited: lastFile.setText(JSON.stringify(root.remembered))
    }

    // Caps Lock has no key event, so read the keyboard LED while the screen waits for input.
    Process {
        id: capsProbe
        command: ["sh", "-c", "cat /sys/class/leds/*capslock/brightness 2>/dev/null | grep -q 1 && echo 1 || echo 0"]
        stdout: StdioCollector {
            onStreamFinished: root.caps = text.trim() === "1"
        }
    }
    Timer {
        interval: 400
        repeat: true
        running: root.typing
        triggeredOnStart: true
        onTriggered: capsProbe.running = true
    }
}
