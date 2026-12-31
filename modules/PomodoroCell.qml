import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Always-visible Deep Focus cell left of the clock.
// - Idle: minimal "armed beacon" pill (accent hairline chamfer, breathing corner pip,
//   and periodic phosphor raster sweep) inviting one-click access to Today's tasks & launch.
// - Active: live timer, truncated 1-line goal, ACTrain 5-segment meter, and progress strip.
// Left click opens the Focus/Tasks popup, right click opens Thought Offload, middle click toggles/starts.
Item {
    id: root

    property bool active: false
    signal toggle()

    implicitWidth: cell.implicitWidth + (root.idle ? 2 : 0)
    implicitHeight: Theme.cellHeight

    readonly property bool idle: !Pomodoro.active
    readonly property bool hasTasks: Pomodoro.openTodayCount > 0
    readonly property color idleAccent: hasTasks ? Theme.copper : Theme.brass
    readonly property bool isDrift: Pomodoro.driftActive && Pomodoro.lockedIn
    readonly property bool isReorient: Pomodoro.feedbackPulse === "reorient"
    readonly property bool isFlowCue: Pomodoro.feedbackPulse === "flowcue"
    readonly property string goalChip: {
        const g = (Pomodoro.currentGoal || "").trim();
        if (!g || Pomodoro.phase !== "focus") return "";
        return g.length > 18 ? g.slice(0, 17) + "…" : g;
    }

    // Gentle breathing pulse for the idle beacon and drift indicator.
    property real beaconPulse: 1.0
    SequentialAnimation on beaconPulse {
        running: root.idle && root.visible && !Theme.reduceMotion
        loops: Animation.Infinite
        NumberAnimation { from: 1.0; to: 0.42; duration: 1150; easing.type: Easing.InOutSine }
        NumberAnimation { from: 0.42; to: 1.0; duration: 1150; easing.type: Easing.InOutSine }
    }

    property real driftPulse: 1.0
    SequentialAnimation on driftPulse {
        running: root.isDrift && root.visible && !Theme.reduceMotion
        loops: Animation.Infinite
        NumberAnimation { from: 1.0; to: 0.35; duration: 650; easing.type: Easing.InOutSine }
        NumberAnimation { from: 0.35; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
    }

    // Periodic phosphor raster sweep across the idle cell every 3.6 s.
    property real sweepPos: -0.35
    Timer {
        interval: 3600
        repeat: true
        running: root.idle && root.visible && !root.active && !Theme.reduceMotion
        triggeredOnStart: true
        onTriggered: idleSweepAnim.restart()
    }
    NumberAnimation {
        id: idleSweepAnim
        target: root
        property: "sweepPos"
        from: -0.25
        to: 1.35
        duration: 640
        easing.type: Easing.OutCubic
    }

    // Armed hairline chamfer border when idle (gives this cell unmistakable visual pull).
    Chamfer {
        visible: root.idle
        anchors.fill: parent
        cut: Theme.cut
        fillColor: cell.hovered || root.active ? Theme.ivory : root.idleAccent
        opacity: cell.hovered || root.active ? 0.95 : (0.55 + 0.45 * root.beaconPulse)
        Behavior on fillColor { ColorAnimation { duration: Theme.animMs } }
    }

    Cell {
        id: cell
        anchors.fill: parent
        anchors.margins: root.idle ? 1 : 0
        interactive: true
        active: root.active
        hPad: root.idle ? 9 : Theme.pad
        spacing: 7
        onClicked: m => {
            if (m.button === Qt.RightButton) Pomodoro.openOffload();
            else if (m.button === Qt.MiddleButton) {
                if (Pomodoro.active) Pomodoro.toggle();
                else Pomodoro.openStartPrompt("");
            } else root.toggle();
        }

        // ── Idle Armed-Beacon Content ─────────────────────
        Glyph {
            visible: root.idle
            path: Icons.zap
            size: 13
            color: cell.hovered || root.active ? Theme.ivory : root.idleAccent
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        Lb {
            visible: root.idle
            text: root.hasTasks ? "FOCUS" : "TASKS"
            color: Theme.ivory
        }

        Mono {
            visible: root.idle
            text: String(Math.min(9, Pomodoro.openTodayCount)).padStart(2, "0")
            font.pixelSize: 11
            color: root.hasTasks ? Theme.brass : Theme.dust
        }

        // ── Active Session Content ────────────────────────
        Glyph {
            visible: !root.idle
            path: Pomodoro.isIgnition ? Icons.zap : Icons.tomato
            size: 14
            opacity: root.isDrift ? root.driftPulse : 1.0
            color: root.isDrift ? Theme.copper
                 : root.isReorient ? Theme.sage
                 : Pomodoro.phase !== "focus" ? Theme.brass
                 : Pomodoro.isIgnition ? Theme.sage
                 : Theme.rust
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        Lb {
            visible: !root.idle
            text: Pomodoro.shortLabel
            color: root.isDrift ? Theme.copper
                 : root.isReorient ? Theme.sage
                 : root.isFlowCue ? Theme.brass
                 : Theme.dust
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        Txt {
            visible: !root.idle && root.goalChip !== ""
            text: root.goalChip
            font.pixelSize: 11
            color: Theme.ash
        }

        Mono {
            visible: !root.idle
            text: Pomodoro.ended ? (Pomodoro.ignitionDone ? "IGN+" : "DONE") : Pomodoro.fmt(Pomodoro.secsLeft)
            color: root.isDrift ? Theme.copper
                 : root.isReorient ? Theme.sage
                 : (Pomodoro.running || Pomodoro.ended) ? Theme.ivory
                 : Theme.ash
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        // ACTrain 5-segment focus micro-meter during active focus phase.
        SegMeter {
            visible: !root.idle && Pomodoro.phase === "focus"
            count: 5
            filled: Math.max(1, Math.min(5, Math.round(Pomodoro.focusScore / 20)))
            segW: 2
            segH: 8
            onColor: root.isDrift ? Theme.copper
                   : root.isReorient ? Theme.sage
                   : Pomodoro.isIgnition ? Theme.sage
                   : Theme.teal
            offColor: Theme.steel
            opacity: root.isDrift ? root.driftPulse : 1.0
        }
    }

    // Phosphor raster sweep overlay across the idle cell (pure visual, click-through).
    Item {
        visible: root.idle && idleSweepAnim.running && !Theme.reduceMotion
        anchors.fill: parent
        anchors.margins: 1
        clip: true

        Rectangle {
            y: 0
            height: parent.height
            width: 28
            x: root.sweepPos * parent.width - width
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(root.idleAccent.r, root.idleAccent.g, root.idleAccent.b, 0.0) }
                GradientStop { position: 1.0; color: Qt.rgba(root.idleAccent.r, root.idleAccent.g, root.idleAccent.b, 0.30) }
            }
        }
        Rectangle {
            y: 0
            height: parent.height
            width: 2
            x: root.sweepPos * parent.width
            color: Theme.ivory
            opacity: 0.65
        }
    }

    // Idle top accent bar + breathing corner beacon pip.
    Rectangle {
        visible: root.idle && !root.active
        x: Theme.cut
        y: 1
        width: Math.max(0, parent.width - Theme.cut - 2)
        height: 2
        color: root.idleAccent
        opacity: 0.45 + 0.55 * root.beaconPulse
    }

    Rectangle {
        visible: root.idle
        x: 4
        y: 4
        width: 3
        height: 3
        color: root.hasTasks ? Theme.sage : Theme.copper
        opacity: root.beaconPulse
    }

    // Active progress line along the bottom edge, short of the chamfer.
    Rectangle {
        visible: !root.idle
        x: 0
        y: parent.height - 2
        width: parent.width - 4
        height: 2
        color: Theme.steel

        Rectangle {
            width: parent.width * Pomodoro.progress
            height: 2
            color: root.isDrift ? Theme.copper
                 : root.isReorient ? Theme.sage
                 : Pomodoro.ended ? Theme.copper
                 : (Pomodoro.isFlow && Pomodoro.progress >= 1) ? Theme.brass
                 : Pomodoro.running ? Pomodoro.tint
                 : Theme.dust
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }
    }

    Rectangle {
        visible: !root.idle && (Pomodoro.ended || root.isDrift)
        x: 3
        y: 3
        width: 2
        height: 2
        color: Theme.copper
    }
}
