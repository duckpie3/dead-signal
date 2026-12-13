import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components

// Active window: app tag + title (the title scrolls when it does not fit).
Item {
    id: root

    readonly property var tl: ToplevelManager.activeToplevel
    readonly property string app: tl && tl.appId ? tl.appId.split(".").pop().toUpperCase().slice(0, 10) : "IDLE"
    readonly property string title: tl && tl.title ? tl.title : "no active window"

    property real badgeFlash: 0
    onAppChanged: if (!Theme.reduceMotion) switchPulse.restart()

    ParallelAnimation {
        id: switchPulse
        NumberAnimation {
            target: titleRow
            property: "opacity"
            from: 0.45
            to: 1.0
            duration: Theme.animMs
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: titleRow
            property: "anchors.verticalCenterOffset"
            from: 2
            to: 0
            duration: Theme.animMs
            easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            NumberAnimation { target: root; property: "badgeFlash"; from: 0; to: 1; duration: 60 }
            NumberAnimation { target: root; property: "badgeFlash"; from: 1; to: 0; duration: 220; easing.type: Easing.OutCubic }
        }
    }

    RowLayout {
        id: titleRow
        anchors.centerIn: parent
        width: Math.min(parent.width, implicitWidth)
        spacing: 10

        Rectangle {
            id: appBadge
            color: "transparent"
            border.width: 1
            border.color: Theme.steel
            implicitWidth: tag.implicitWidth + 10
            implicitHeight: tag.implicitHeight + 2

            Behavior on implicitWidth {
                NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic }
            }

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: 1
                border.color: Theme.ash
                opacity: root.badgeFlash
            }

            Lb {
                id: tag
                anchors.centerIn: parent
                text: root.app
            }
        }

        Marquee {
            Layout.fillWidth: true
            Layout.preferredHeight: 14
            text: root.title
            color: root.tl ? Theme.ivory : Theme.dust
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }
    }
}
