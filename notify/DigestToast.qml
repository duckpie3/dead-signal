import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Summary banner shown when a held notification batch releases (on break or scheduled window).
Item {
    id: root

    readonly property var d: Notifs.digestToast

    visible: d !== null
    width: 360
    implicitWidth: 360
    implicitHeight: visible ? body.implicitHeight + 2 : 0
    clip: true

    property real showP: 1
    onDChanged: {
        if (d !== null) {
            if (Theme.reduceMotion) { showP = 1; return; }
            enterAnim.restart();
        }
    }

    NumberAnimation {
        id: enterAnim
        target: root
        property: "showP"
        from: 0
        to: 1
        duration: Theme.animMed
        easing.type: Easing.OutQuart
    }

    readonly property string reasonLabel: {
        if (!d) return "";
        if (d.reason === "break") return "BREAK RELEASE";
        if (d.reason === "schedule") return "SCHEDULED · " + (d.slot || "");
        return "DIGEST FLUSH";
    }

    Item {
        width: root.width
        height: root.height
        x: Math.round((1 - root.showP) * 32)
        opacity: root.showP

        Chamfer { anchors.fill: parent; cut: 8; fillColor: Theme.steel }
        Chamfer { anchors.fill: parent; anchors.margins: 1; cut: 7; fillColor: Theme.panel }

        HoverHandler { onHoveredChanged: Notifs.digestToastPaused = hovered }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: Notifs.openCenter()
        }

        ColumnLayout {
            id: body
            x: 1
            y: 1
            width: parent.width - 2
            spacing: 0

            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 7
                implicitHeight: 2
                color: Theme.brass
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 8
                Layout.topMargin: 8
                spacing: 8

                Rectangle { implicitWidth: 6; implicitHeight: 6; color: Theme.brass }
                Lb { text: "NOTIFICATION DIGEST"; Layout.fillWidth: true; color: Theme.brass }
                Lb { text: root.reasonLabel; color: Theme.dust }
                IconButton { path: Icons.close; onClicked: Notifs.closeDigestToast() }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.topMargin: 4
                spacing: 10

                Glyph { path: Icons.inbox; size: 18; color: Theme.teal }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Txt {
                        Layout.fillWidth: true
                        text: root.d
                            ? (root.d.count + (root.d.count === 1 ? " held notification ready" : " held notifications ready"))
                            : ""
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }
                    Lb {
                        text: "Review or reply inline without opening chat apps"
                        color: Theme.dust
                    }
                }
            }

            RowLayout {
                Layout.leftMargin: 14
                Layout.topMargin: 10
                spacing: 6

                ActionButton { label: "Review"; primary: true; accent: Theme.brass; onClicked: Notifs.openCenter() }
                ActionButton { label: "Mark read"; onClicked: Notifs.markAllRead() }
                ActionButton { label: "Dismiss"; onClicked: Notifs.closeDigestToast() }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.topMargin: 10
                Layout.bottomMargin: 11
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Repeater {
                        model: 30
                        Rectangle {
                            required property int index
                            Layout.fillWidth: true
                            implicitHeight: 2
                            color: Notifs.digestToastTotal > 0
                                && index < Math.ceil(Notifs.digestToastLeft / Notifs.digestToastTotal * 30)
                                ? Theme.brass : Theme.steel
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        }
                    }
                }

                Lb {
                    Layout.preferredWidth: 34
                    horizontalAlignment: Text.AlignRight
                    text: Math.ceil(Notifs.digestToastLeft / 1000) + "s"
                }
            }
        }
    }
}
