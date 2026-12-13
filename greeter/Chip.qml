import QtQuick
import qs.config
import qs.components

// A choice among a few: Dust text, Cold Steel when chosen with a 2 px copper bar on top.
Item {
    id: root

    property string text: ""
    property bool on: false

    signal clicked()

    implicitWidth: label.implicitWidth + 20
    implicitHeight: 22

    Rectangle {
        anchors.fill: parent
        color: root.on ? Theme.steel : mouse.containsMouse ? Theme.panel : "transparent"
    }
    Rectangle { visible: root.on; width: parent.width; height: 2; color: Theme.copper }

    Mono {
        id: label
        anchors.centerIn: parent
        text: root.text
        font.pixelSize: 10
        font.letterSpacing: 0.4
        color: root.on || mouse.containsMouse ? Theme.ivory : Theme.dust
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
