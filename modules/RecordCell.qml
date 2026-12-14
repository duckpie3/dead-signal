import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Active screen recording cell in the bar. Hidden when idle.
// Left click: open recording popup. Middle / right click: stop & save immediately.
Item {
    id: root

    property bool active: false
    signal toggle()

    visible: Recorder.recording || Recorder.stopping
    implicitWidth: cell.implicitWidth
    implicitHeight: cell.implicitHeight

    Cell {
        id: cell
        anchors.fill: parent
        interactive: true
        active: root.active
        spacing: 7
        onClicked: m => {
            if (m.button === Qt.MiddleButton || m.button === Qt.RightButton) Recorder.stop();
            else root.toggle();
        }

        // Pulsing REC pixel.
        Rectangle {
            implicitWidth: 6
            implicitHeight: 6
            color: Theme.rust

            SequentialAnimation on opacity {
                running: Recorder.recording && !Recorder.stopping && !Theme.reduceMotion
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: 0.25; duration: 650; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.25; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
            }
        }

        Lb {
            text: Recorder.stopping ? "SAV" : "REC"
            color: Theme.rust
        }

        Mono {
            text: Recorder.stopping ? "…" : Recorder.fmt(Recorder.elapsed)
            color: Theme.ivory
        }

        Glyph {
            visible: Recorder.audioMode !== "none"
            path: Recorder.audioMode === "mic" ? Icons.mic : Icons.volume
            size: 11
            color: Theme.ash
        }
    }

    // Subtle rust bottom rail along the cell, stopping short of the chamfer.
    Rectangle {
        x: 0
        y: parent.height - 2
        width: parent.width - Theme.cut
        height: 2
        color: Theme.rust
        opacity: Recorder.stopping ? 0.5 : 0.9
    }
}
