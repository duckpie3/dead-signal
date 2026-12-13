import QtQuick
import qs.config

// 3x5 dot-matrix "HH:MM" display with faint unlit pixels.
// Uses a fixed 62-pixel matrix so digit transitions fade smoothly like a VFD display.
Item {
    id: root

    property string text: "00:00"
    property int pixel: 2
    property int gap: 1
    property color lit: Theme.brass
    property color unlit: Theme.steel
    property bool pulseColon: true

    readonly property int step: pixel + gap
    implicitWidth: 17 * step - gap
    implicitHeight: 5 * step - gap

    readonly property var glyphs: ({
        "0": ["111", "101", "101", "101", "111"],
        "1": ["010", "110", "010", "010", "111"],
        "2": ["111", "001", "111", "100", "111"],
        "3": ["111", "001", "111", "001", "111"],
        "4": ["101", "101", "111", "001", "001"],
        "5": ["111", "100", "111", "001", "111"],
        "6": ["111", "100", "111", "101", "111"],
        "7": ["111", "001", "001", "001", "001"],
        "8": ["111", "101", "111", "101", "111"],
        "9": ["111", "101", "111", "001", "111"]
    })

    // Column offsets of the four digits (d d : d d); colon sits at column 8.
    readonly property var digitOffsets: [0, 4, 10, 14]
    readonly property var digitIndices: [0, 1, 3, 4]
    readonly property string norm: (root.text + "00:00").slice(0, 5)

    property real colonAlpha: 1.0

    SequentialAnimation on colonAlpha {
        running: root.pulseColon && root.visible && !Theme.reduceMotion
        loops: Animation.Infinite
        NumberAnimation { from: 1.0; to: 0.35; duration: 500; easing.type: Easing.InOutSine }
        NumberAnimation { from: 0.35; to: 1.0; duration: 500; easing.type: Easing.InOutSine }
    }

    // 4 digits × 15 pixels = 60 pixels, plus 2 colon pixels = 62 persistent delegates.
    Repeater {
        model: 62
        Rectangle {
            required property int index
            readonly property bool isColon: index >= 60
            readonly property int digitSlot: isColon ? -1 : Math.floor(index / 15)
            readonly property int sub: isColon ? (index - 60) : (index % 15)
            readonly property int r: isColon ? (sub === 0 ? 1 : 3) : Math.floor(sub / 3)
            readonly property int c: isColon ? 8 : (root.digitOffsets[digitSlot] + (sub % 3))
            readonly property bool on: {
                if (isColon) return root.norm[2] === ":";
                const ch = root.norm[root.digitIndices[digitSlot]];
                const g = root.glyphs[ch] || root.glyphs["0"];
                return g[r][sub % 3] === "1";
            }

            x: c * root.step
            y: r * root.step
            width: root.pixel
            height: root.pixel
            color: on ? root.lit : root.unlit
            opacity: isColon ? (on ? root.colonAlpha : 1.0) : 1.0

            Behavior on color { ColorAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
        }
    }
}
