import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.config
import qs.services

// One per screen. The screen starts black; the login screen is laid down from the top behind one copper
// line. When the password is accepted the same line sweeps down and clears it, and the session starts.
PanelWindow {
    id: win

    required property var modelData
    screen: modelData
    readonly property bool primary: modelData === Quickshell.screens[0]

    color: Theme.stage
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "deadsignal-greeter"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: win.primary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property real boot: Theme.reduceMotion ? 1 : 0       // 0 → 1: the screen is drawn in
    property real wipe: 0                                  // 0 → 1: the screen is cleared
    readonly property real bottomCut: boot * height
    readonly property real topCut: wipe * height

    NumberAnimation on boot {
        running: !Theme.reduceMotion
        from: 0
        to: 1
        duration: 900
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.65, 0, 0.35, 1, 1, 1]
    }

    NumberAnimation {
        id: sweep
        target: win
        property: "wipe"
        from: 0
        to: 1
        duration: Theme.reduceMotion ? 0 : 900
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.65, 0, 0.35, 1, 1, 1]
    }

    Connections {
        target: GreeterState
        function onWipeChanged() { if (GreeterState.wipe) sweep.restart(); }
    }

    Item {
        x: 0
        y: win.topCut
        width: win.width
        height: Math.max(0, win.bottomCut - win.topCut)
        clip: true

        GreeterScene {
            y: -win.topCut
            width: win.width
            height: win.height
            takesInput: win.primary
        }
    }

    Rectangle {
        visible: win.boot > 0 && win.boot < 1
        y: win.bottomCut
        width: win.width
        height: 1
        color: Theme.copper
        Rectangle { y: -2; width: 6; height: 5; color: Theme.copper }
    }
    Rectangle {
        visible: win.wipe > 0 && win.wipe < 1
        y: win.topCut
        width: win.width
        height: 1
        color: Theme.copper
        Rectangle { y: -2; width: 6; height: 5; color: Theme.copper }
    }
}
