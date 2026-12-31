import QtQuick
import qs.config
import qs.components

// Chamfered instrument-plate tab used across popups, launcher, capture, wallpaper, and focus overlays.
Item {
    id: root

    property string label: ""
    property string sub: ""                  // optional muted readout (e.g. "3m", "25m", "∞", "04")
    property string icon: ""                 // optional SVG path for icon-only tabs
    property int iconSize: 15
    property bool active: false
    property color accent: Theme.copper
    property bool showLed: icon === ""
    property bool ledCustom: false           // use ledColor / ledActive instead of tab active state
    property color ledColor: Theme.teal
    property bool ledActive: false
    property int cut: 4
    property int hPad: icon !== "" && label === "" ? 8 : 10

    readonly property bool hovered: mouse.containsMouse
    readonly property int ledSize: cut >= 5 ? 5 : 4
    readonly property color effectiveLedColor: ledCustom
        ? ledColor
        : (active ? accent : (hovered ? Theme.ash : Theme.steel))
    readonly property bool effectiveLedLit: ledCustom ? ledActive : active

    signal clicked()

    implicitWidth: Math.ceil(contentRow.implicitWidth) + hPad * 2
    implicitHeight: 26

    scale: mouse.pressed ? 0.97 : 1.0
    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuad } }

    // Outer chamfered perimeter frame.
    Chamfer {
        anchors.fill: parent
        cut: root.cut
        fillColor: root.active
            ? Theme.mix(Theme.steel, root.accent, 0.80)
            : (root.hovered ? Theme.mix(Theme.steel, Theme.ash, 0.55) : Theme.steel)
    }

    // Inner recessed plate with subtle accent wash when active.
    Chamfer {
        anchors.fill: parent
        anchors.margins: 1
        cut: Math.max(2, root.cut - 1)
        fillColor: root.active
            ? Theme.mix(Theme.bg, root.accent, 0.14)
            : (root.hovered ? Theme.mix(Theme.bg, Theme.panel, 0.70) : Theme.bg)
    }

    // Top-right 2x2 signal pip (sits cleanly in the uncut 90° corner).
    Rectangle {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: root.cut >= 5 ? 4 : 3
        anchors.rightMargin: root.cut >= 5 ? 5 : 4
        width: 2
        height: 2
        color: root.active ? root.accent : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.animMs } }
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: root.cut >= 5 ? 6 : 5

        // Square LED status pip with subtle phosphor halo when lit.
        Item {
            visible: root.showLed
            width: root.ledSize
            height: root.ledSize
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                anchors.centerIn: parent
                width: parent.width + 4
                height: parent.height + 4
                color: root.effectiveLedColor
                opacity: root.effectiveLedLit ? 0.24 : 0
                Behavior on color { ColorAnimation { duration: Theme.animMs } }
                Behavior on opacity { NumberAnimation { duration: Theme.animMs } }
            }

            Rectangle {
                anchors.fill: parent
                color: root.effectiveLedColor
                Behavior on color { ColorAnimation { duration: Theme.animMs } }
            }
        }

        Glyph {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            path: root.icon
            size: root.iconSize
            color: root.active ? Theme.ivory : (root.hovered ? Theme.ash : Theme.dust)
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        Lb {
            id: labelText
            visible: root.label !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.active ? Theme.ivory : (root.hovered ? Theme.ash : Theme.dust)
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        Lb {
            id: subText
            visible: root.sub !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.sub
            color: root.active ? Theme.mix(Theme.dust, Theme.ash, 0.45) : Theme.dust
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
