import QtQuick
import qs.config

// Small square icon button with hover fill and a keyboard focus ring.
Item {
    id: root

    property string path: ""
    property color color: Theme.ash

    signal clicked()

    implicitWidth: 24
    implicitHeight: 24
    activeFocusOnTab: true
    scale: mouse.pressed ? 0.92 : 1.0
    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuad } }

    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    Rectangle {
        anchors.fill: parent
        color: mouse.containsMouse ? Theme.steel : "transparent"
        border.width: root.activeFocus ? 1 : 0
        border.color: Theme.ivory
        Behavior on color { ColorAnimation { duration: Theme.animMs } }
    }

    Glyph {
        anchors.centerIn: parent
        path: root.path
        color: mouse.containsMouse ? Theme.ivory : root.color
        size: 12
        Behavior on color { ColorAnimation { duration: Theme.animMs } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
