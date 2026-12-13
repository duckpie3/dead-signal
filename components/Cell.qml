import QtQuick
import QtQuick.Layouts
import qs.config

// A bar cell: chamfered Dead Panel surface with a centered row of content.
Item {
    id: root

    property color bg: Theme.panel
    property color hoverBg: Theme.steel
    property bool interactive: false
    property bool active: false
    property bool flat: false          // no surface (used for plain labels)
    property int hPad: Theme.pad
    // Inside a cluster: no own surface, only a hover fill, a divider on the left, and the
    // cluster's chamfered corners on the outermost cells.
    property bool grouped: false
    property bool groupFirst: false
    property bool groupLast: false
    property alias spacing: row.spacing
    property alias hovered: mouse.containsMouse
    default property alias content: row.data

    signal clicked(var mouse)
    signal wheeled(var wheel)

    implicitHeight: Theme.cellHeight
    implicitWidth: row.implicitWidth + hPad * 2

    Chamfer {
        anchors.fill: parent
        visible: !root.flat && !root.grouped
        cut: Theme.cut
        fillColor: root.interactive && (mouse.containsMouse || root.active) ? root.hoverBg : root.bg
    }

    Chamfer {
        anchors.fill: parent
        visible: root.grouped
        cutTL: root.groupFirst ? Theme.cut : 0
        cutBR: root.groupLast ? Theme.cut : 0
        fillColor: root.interactive && (mouse.containsMouse || root.active) ? root.hoverBg : "transparent"
    }

    // Active copper bar along the top edge when this cell's popup/overlay is open.
    Rectangle {
        visible: !root.flat && width > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        height: 2
        width: root.active ? Math.max(0, parent.width - (root.grouped && !root.groupFirst ? 2 : Theme.cut + 2)) : 0
        color: Theme.copper
        Behavior on width {
            NumberAnimation {
                duration: Theme.animMs
                easing.type: Easing.OutCubic
            }
        }
    }

    Rectangle {
        visible: root.grouped && !root.groupFirst
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: 14
        color: Theme.steel
    }

    // Sits below the content so child MouseAreas (tray icons) win.
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: m => root.clicked(m)
        onWheel: w => root.wheeled(w)
    }

    RowLayout {
        id: row
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root.interactive && mouse.pressed ? 1 : 0
        spacing: 8
        Behavior on anchors.verticalCenterOffset {
            NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuad }
        }
    }
}
