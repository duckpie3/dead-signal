import QtQuick
import qs.config

// 15x13 dot-matrix tomato specimen that drains row-by-row from top to bottom.
// Follows the Dead Signal pixel + gap rule and reacts to phase, pause, and done states.
Item {
    id: root

    property real progress: 0           // 0 = full, 1 = empty
    property bool running: false
    property bool ended: false
    property color bodyColor: Theme.rust
    property color stemColor: Theme.sage
    property color shellColor: Theme.steel
    property color emptyColor: Theme.bg
    property int pixel: 5
    property int gap: 2

    readonly property int cols: 15
    readonly property int rows: 13
    readonly property int step: pixel + gap
    readonly property int minBodyRow: 3
    readonly property int maxBodyRow: 11
    readonly property int bodyRows: maxBodyRow - minBodyRow + 1

    // Exact 15-char rows: S = stem/calyx, O = outer shell, B = liquid body, H = specular highlight.
    readonly property var sprite: [
        ".......S.......",
        "....SS.S.SS....",
        "...OOSSSSSOO...",
        "..OBBSSSSSBBO..",
        ".OBBHBBBBBBBBO.",
        ".OBHBBBBBBBBBO.",
        ".OBBBBBBBBBBBO.",
        ".OBBBBBBBBBBBO.",
        ".OBBBBBBBBBBBO.",
        ".OBBBBBBBBBBBO.",
        "..OBBBBBBBBBO..",
        "...OBBBBBBBO...",
        ".....OOOOO....."
    ]

    // Flatten sprite once into a persistent delegate model.
    readonly property var pixels: {
        const out = [];
        for (let r = 0; r < rows; r++) {
            const line = sprite[r];
            for (let c = 0; c < cols; c++) {
                const ch = line[c];
                if (ch !== ".") out.push({ c: c, r: r, k: ch });
            }
        }
        return out;
    }

    // Current waterline level in body rows (0 = completely full, bodyRows = completely empty).
    readonly property real clamped: Math.max(0, Math.min(1, progress))
    readonly property real waterLine: minBodyRow + clamped * bodyRows
    readonly property int surfaceRow: Math.min(maxBodyRow, Math.floor(waterLine))
    readonly property real rowFrac: waterLine - Math.floor(waterLine)

    // Subtle 1 Hz lateral ripple on the waterline while running.
    property int shimmerPhase: 0
    Timer {
        interval: 650
        repeat: true
        running: root.running && !root.ended && root.visible && !Theme.reduceMotion
        onTriggered: root.shimmerPhase = (root.shimmerPhase + 1) % 4
    }

    // Copper pulse on the shell when a phase has ended and awaits input.
    property real endPulse: 1.0
    SequentialAnimation on endPulse {
        running: root.ended && root.visible && !Theme.reduceMotion
        loops: Animation.Infinite
        NumberAnimation { from: 1.0; to: 0.4; duration: 600; easing.type: Easing.InOutSine }
        NumberAnimation { from: 0.4; to: 1.0; duration: 600; easing.type: Easing.InOutSine }
    }

    implicitWidth: cols * step - gap
    implicitHeight: rows * step - gap

    Repeater {
        model: root.pixels

        Rectangle {
            id: px
            required property var modelData
            readonly property int r: modelData.r
            readonly property int c: modelData.c
            readonly property string k: modelData.k
            readonly property bool isBody: k === "B" || k === "H"

            // Row-by-row drain with a gentle animated meniscus across the active waterline row.
            readonly property bool submerged: {
                if (!isBody) return true;
                if (root.clamped >= 1) return false;
                if (r > root.surfaceRow) return true;
                if (r < root.surfaceRow) return false;
                // Surface row: subtly shimmer individual pixels as the row drains away.
                if (root.running && !root.ended && !Theme.reduceMotion) {
                    const wave = ((c + root.shimmerPhase) % 4 === 0) ? 0.16
                               : ((c + root.shimmerPhase) % 4 === 2) ? -0.10 : 0.0;
                    return (root.rowFrac + wave) < 0.72;
                }
                return root.rowFrac < 0.5;
            }

            readonly property bool isCrest: isBody && submerged && !root.ended && root.clamped > 0.02
                && root.clamped < 0.99 && r === root.surfaceRow

            x: c * root.step
            y: r * root.step
            width: root.pixel
            height: root.pixel

            color: {
                if (k === "S") return root.stemColor;
                if (k === "O") return root.ended ? Theme.copper : root.shellColor;
                if (!submerged) return root.emptyColor;
                if (isCrest) return Theme.ivory;
                if (k === "H") return Qt.lighter(root.bodyColor, 1.28);
                return root.bodyColor;
            }

            opacity: {
                if (k === "O" && root.ended) return root.endPulse;
                if (isBody && !submerged) return 0.75;
                if (isCrest) return 0.85;
                return 1.0;
            }

            border.width: (isBody && !submerged) ? 1 : 0
            border.color: root.shellColor

            Behavior on color { ColorAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
        }
    }
}
