import QtQuick
import qs.config
import qs.components

// APPS / CMD / CALC / WIN selector in the launcher header.
Item {
    id: root

    property string label: ""
    property bool active: false

    signal clicked()

    implicitWidth: text.implicitWidth + 18
    implicitHeight: 24

    Rectangle {
        anchors.fill: parent
        color: root.active || mouse.containsMouse ? Theme.steel : "transparent"
        opacity: root.active ? 1 : 0.6
        Behavior on color { ColorAnimation { duration: Theme.animMs } }
        Behavior on opacity { NumberAnimation { duration: Theme.animMs } }
    }

    // Copper bar on the active tab, expanding smoothly from center.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.active ? parent.width : 0
        height: 2
        color: Theme.copper
        Behavior on width { NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
    }

    Lb {
        id: text
        anchors.centerIn: parent
        text: root.label
        color: root.active ? Theme.ivory : (mouse.containsMouse ? Theme.ash : Theme.dust)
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
