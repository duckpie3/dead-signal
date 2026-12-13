import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Now playing: state icon, title, artist, and a progress line along the bottom edge.
// Click: popup. Middle click: play / pause. Scroll: next / previous track.
// Hidden when no player is running.
Cell {
    id: root

    signal toggle()

    visible: Media.present
    interactive: true
    spacing: 8

    property real lastWheel: 0

    onClicked: m => {
        if (m.button === Qt.MiddleButton) Media.toggle();
        else root.toggle();
    }
    onWheeled: w => {
        const now = Date.now();
        if (now - root.lastWheel < 350) return;
        root.lastWheel = now;
        if (w.angleDelta.y > 0) Media.prev(); else Media.next();
    }

    Glyph {
        path: Media.playing ? Icons.pause : Icons.play
        color: Media.playing ? Theme.teal : Theme.ash
        Behavior on color { ColorAnimation { duration: Theme.animMs } }
    }

    // Subtle 3-bar pixel equalizer while playing.
    Row {
        spacing: 1
        visible: Media.playing && !Theme.reduceMotion
        Layout.alignment: Qt.AlignVCenter

        Repeater {
            model: [
                { lo: 3, hi: 9, ms: 340 },
                { lo: 2, hi: 10, ms: 460 },
                { lo: 3, hi: 8, ms: 390 }
            ]
            Item {
                id: eqBar
                required property var modelData
                width: 2
                height: 10
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: 2
                    height: eqBar.modelData.lo
                    color: Theme.teal
                    SequentialAnimation on height {
                        running: Media.playing && root.visible && !Theme.reduceMotion
                        loops: Animation.Infinite
                        NumberAnimation {
                            from: eqBar.modelData.lo
                            to: eqBar.modelData.hi
                            duration: eqBar.modelData.ms
                            easing.type: Easing.InOutSine
                        }
                        NumberAnimation {
                            from: eqBar.modelData.hi
                            to: eqBar.modelData.lo
                            duration: eqBar.modelData.ms
                            easing.type: Easing.InOutSine
                        }
                    }
                }
            }
        }
    }

    Marquee {
        Layout.preferredWidth: Math.min(150, implicitWidth)
        text: Media.title
        color: Media.playing ? Theme.ivory : Theme.ash
        Behavior on color { ColorAnimation { duration: Theme.animMs } }
    }

    Marquee {
        visible: Media.artist !== ""
        Layout.preferredWidth: Math.min(96, implicitWidth)
        text: Media.artist
        color: Theme.dust
    }

    // Progress. Stops short of the cell's cut corner.
    Rectangle {
        visible: Media.len > 0
        parent: root
        x: 0
        y: root.height - 2
        width: root.width - Theme.cut
        height: 2
        color: Theme.steel

        Rectangle {
            width: parent.width * Media.pct
            height: 2
            color: Media.playing ? Theme.teal : Theme.dust
            Behavior on width { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }
    }
}
