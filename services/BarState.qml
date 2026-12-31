pragma Singleton

import Quickshell
import QtQuick

// Shared popup control for Bar instances (used by IPC to open, toggle, or close bar popups).
Singleton {
    id: root

    signal popupAction(string action, string name)

    function open(name)   { popupAction("open", name || ""); }
    function toggle(name) { popupAction("toggle", name || ""); }
    function close()      { popupAction("close", ""); }
}
