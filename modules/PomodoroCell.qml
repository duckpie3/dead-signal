import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Ambient Deep Focus pill in the bar, left of the clock. Hidden while idle.
// Left click opens the focus popup, right click opens 2-second Thought Offload, middle click toggles pause.
// Quiet while focused; pulses copper on drift (-2.5 / -1.3) and flashes calm sage on reorientation (+1.0).
Item {
    id: root

    property bool active: false
    signal toggle()

    visible: Pomodoro.active
    implicitWidth: cell.implicitWidth
    implicitHeight: cell.implicitHeight

    readonly property bool isDrift: Pomodoro.driftActive && Pomodoro.lockedIn
    readonly property bool isReorient: Pomodoro.feedbackPulse === "reorient"
    readonly property bool isFlowCue: Pomodoro.feedbackPulse === "flowcue"
    readonly property string goalChip: {
        const g = (Pomodoro.currentGoal || "").trim();
        if (!g || Pomodoro.phase !== "focus") return "";
        return g.length > 18 ? g.slice(0, 17) + "…" : g;
    }

    property real driftPulse: 1.0
    SequentialAnimation on driftPulse {
        running: root.isDrift && root.visible && !Theme.reduceMotion
        loops: Animation.Infinite
        NumberAnimation { from: 1.0; to: 0.35; duration: 650; easing.type: Easing.InOutSine }
        NumberAnimation { from: 0.35; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
    }

    Cell {
        id: cell
        anchors.fill: parent
        interactive: true
        active: root.active
        spacing: 7
        onClicked: m => {
            if (m.button === Qt.RightButton) Pomodoro.openOffload();
            else if (m.button === Qt.MiddleButton) Pomodoro.toggle();
            else root.toggle();
        }

        Glyph {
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
            text: Pomodoro.shortLabel
            color: root.isDrift ? Theme.copper
                 : root.isReorient ? Theme.sage
                 : root.isFlowCue ? Theme.brass
                 : Theme.dust
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        Txt {
            visible: root.goalChip !== ""
            text: root.goalChip
            font.pixelSize: 11
            color: Theme.ash
        }

        Mono {
            text: Pomodoro.ended ? (Pomodoro.ignitionDone ? "IGN+" : "DONE") : Pomodoro.fmt(Pomodoro.secsLeft)
            color: root.isDrift ? Theme.copper
                 : root.isReorient ? Theme.sage
                 : (Pomodoro.running || Pomodoro.ended) ? Theme.ivory
                 : Theme.ash
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        // ACTrain 5-segment focus micro-meter during focus phase.
        SegMeter {
            visible: Pomodoro.phase === "focus"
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

    // Progress line along the bottom edge, short of the chamfer.
    Rectangle {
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
        visible: Pomodoro.ended || root.isDrift
        x: 3
        y: 3
        width: 2
        height: 2
        color: Theme.copper
    }
}
