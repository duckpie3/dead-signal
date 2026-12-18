import Quickshell
import QtQuick
import qs.config
import qs.components

// Chamfered app icon tile: renders the desktop entry's real icon when Config.launcherIcons is
// enabled and an icon resolves, otherwise falls back to the Dead Signal monochrome letter tile.
Item {
    id: root

    property string iconName: ""
    property string letter: ""
    property int size: 28
    property int cut: 4
    property color tileBg: Theme.bg
    property color frameColor: Theme.steel
    property bool framed: true
    property color letterColor: Theme.ash
    property real iconRatio: 0.64

    implicitWidth: size
    implicitHeight: size

    readonly property string resolvedIcon: (Config.launcherIcons && iconName !== "")
        ? Quickshell.iconPath(iconName, true)
        : ""
    readonly property bool showIcon: resolvedIcon !== "" && img.status === Image.Ready
    readonly property int iconPx: Math.max(12, Math.round(size * iconRatio))

    Chamfer {
        visible: root.framed
        anchors.fill: parent
        cut: root.cut
        fillColor: root.frameColor
    }

    Chamfer {
        anchors.fill: parent
        anchors.margins: root.framed ? 1 : 0
        cut: Math.max(1, root.cut - (root.framed ? 1 : 0))
        fillColor: root.tileBg
    }

    Image {
        id: img
        anchors.centerIn: parent
        width: root.iconPx
        height: root.iconPx
        visible: root.showIcon
        source: root.resolvedIcon
        sourceSize: Qt.size(root.iconPx * 2, root.iconPx * 2)
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: true
    }

    Text {
        anchors.centerIn: parent
        visible: !root.showIcon
        text: root.letter
        color: root.letterColor
        font.family: Theme.mono
        font.pixelSize: Math.max(10, Math.round(root.size * 0.42))
        font.weight: Font.Medium
    }
}
