pragma Singleton

import Quickshell
import QtQuick

// Open / closed state of the launcher, shared by the bar and the IPC handler.
Singleton {
    id: root

    property bool open: false
    property bool instantClose: false
    property string initialQuery: ""       // prefix to start with: "", "> ", "= ", "@ ", "# ", ": "

    function toggle() { open ? hide() : show(""); }

    // name: "", "cmd", "calc", "win", "clip" or "emoji"
    function show(name) {
        const pre = { cmd: "> ", calc: "= ", win: "@ ", clip: "# ", emoji: ": " };
        root.instantClose = false;
        root.initialQuery = pre[name] || "";
        root.open = true;
    }

    function hide() {
        root.instantClose = false;
        root.open = false;
    }

    // Close without exit animation (e.g. right before taking a screenshot).
    function hideImmediate() {
        root.instantClose = true;
        root.open = false;
    }
}
