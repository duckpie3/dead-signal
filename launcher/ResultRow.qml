import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import "Fuzzy.js" as Fuzzy

// One 40 px result. `item` = { name, desc, cat, tile, icon, idx, rel, run }.
Item {
    id: root

    required property var item
    property bool selected: false
    property bool compact: false           // hides category & meter when paired with FlightInspector
    readonly property var catColors: ({
        "NET": Theme.teal, "DEV": Theme.brass, "MEDIA": Theme.sage,
        "SYS": Theme.ash, "WIN": Theme.dust, "CMD": Theme.dust, "CALC": Theme.brass
    })

    signal hovered()
    signal activated()

    Layout.fillWidth: true
    implicitHeight: 40

    Rectangle {
        anchors.fill: parent
        color: root.selected || mouse.containsMouse ? Theme.steel : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.animMs } }
    }

    // Crisp left copper rail in compact/Flight mode.
    Rectangle {
        visible: root.compact
        x: 0
        y: 6
        width: 2
        height: root.selected ? parent.height - 12 : 0
        color: Theme.copper
        Behavior on height { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.compact ? 12 : 10
        anchors.rightMargin: 14
        spacing: 12

        // Selection marker (classic mode).
        Rectangle {
            visible: !root.compact
            implicitWidth: 4
            implicitHeight: 4
            color: root.selected ? Theme.copper : "transparent"
        }

        // Chamfered app icon or letter tile.
        AppTile {
            size: 28
            cut: 4
            iconName: root.item.icon || ""
            letter: root.item.tile || ""
            tileBg: Theme.bg
            frameColor: root.selected ? Theme.ash : Theme.steel
            framed: Config.launcherIcons && (root.item.icon || "") !== ""
            letterColor: root.selected ? Theme.ivory : Theme.ash
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                textFormat: Text.StyledText
                text: Fuzzy.highlight(root.item.name, root.item.idx)
                color: root.selected ? Theme.ivory : Theme.ash
                font.family: Theme.sans
                font.pixelSize: 13
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.item.desc
                color: Theme.dust
                font.family: Theme.sans
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }

        // Compact category pip in Flight mode.
        Rectangle {
            visible: root.compact
            implicitWidth: 5
            implicitHeight: 5
            color: root.catColors[root.item.cat] || Theme.ash
        }

        // Category: square + label (classic mode).
        RowLayout {
            visible: !root.compact
            Layout.preferredWidth: 54
            spacing: 6

            Rectangle {
                implicitWidth: 4
                implicitHeight: 4
                color: root.catColors[root.item.cat] || Theme.ash
            }

            Lb { text: root.item.cat }
        }

        // Relevance / usage, 0-5 segments (classic mode).
        SegMeter {
            visible: !root.compact
            count: 5
            filled: root.item.rel
            segW: 3
            segH: 10
            onColor: root.selected ? Theme.ivory : Theme.ash
        }

        Glyph {
            path: Icons.enter
            color: Theme.ash
            opacity: root.selected ? 1 : 0
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: root.hovered()
        onClicked: root.activated()
    }
}
