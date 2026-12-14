import QtQuick
import qs.config

// Reveals its content behind a raster scanline with a subtle phosphor trail.
// Supports interruptible opening and optional reverse scan-out when closing.
Item {
    id: root

    property bool active: true
    property bool reverseOnClose: false
    property bool fromBottom: false
    property int duration: Theme.animSlow
    property int closeDuration: Theme.reduceMotion ? 0 : 170
    property color lineColor: Theme.brass
    property color closeLineColor: Theme.copper

    default property alias content: full.data

    property real progress: 0
    property bool _closing: false
    readonly property bool closing: _closing
    readonly property bool running: openAnim.running || closeAnim.running
    readonly property bool settled: active && !running && !_closing
    readonly property real revealH: (running || _closing)
        ? Math.max(0, Math.min(height, progress * height))
        : (active ? height : 0)

    signal closed()

    function openNow() {
        closeAnim.stop();
        _closing = false;
        if (Theme.reduceMotion) {
            openAnim.stop();
            progress = 1;
            return;
        }
        openAnim.stop();
        const startP = progress >= 0.99 ? 0 : progress;
        progress = startP;
        openAnim.from = startP;
        openAnim.to = 1;
        openAnim.duration = Math.max(90, Math.round(root.duration * (1 - startP)));
        openAnim.start();
    }

    function closeNow() {
        openAnim.stop();
        if (!reverseOnClose || Theme.reduceMotion || progress <= 0.01) {
            closeAnim.stop();
            _closing = false;
            progress = 0;
            root.closed();
            return;
        }
        _closing = true;
        closeAnim.stop();
        closeAnim.from = progress;
        closeAnim.to = 0;
        closeAnim.duration = Math.max(60, Math.round(root.closeDuration * progress));
        closeAnim.start();
    }

    function snapClosed() {
        openAnim.stop();
        closeAnim.stop();
        _closing = false;
        progress = 0;
        root.closed();
    }

    function restart() {
        progress = 0;
        if (active) openNow();
        else closeNow();
    }

    onActiveChanged: {
        if (active) openNow();
        else closeNow();
    }

    Component.onCompleted: {
        if (active) openNow();
        else progress = 0;
    }

    NumberAnimation {
        id: openAnim
        target: root
        property: "progress"
        easing.type: Easing.OutQuart
    }

    NumberAnimation {
        id: closeAnim
        target: root
        property: "progress"
        easing.type: Easing.InCubic
        onFinished: {
            if (root._closing) {
                root._closing = false;
                root.closed();
            }
        }
    }

    readonly property color activeBeam: root._closing ? root.closeLineColor : root.lineColor
    readonly property real beamY: root.fromBottom ? (root.height - root.revealH) : root.revealH

    Item {
        id: clipBox
        x: 0
        y: root.fromBottom ? (root.height - root.revealH) : 0
        width: root.width
        height: root.revealH
        clip: true
        opacity: root._closing ? Math.min(1, root.progress * 1.35) : Math.min(1, 0.35 + root.progress * 0.65)

        Item {
            id: full
            width: root.width
            height: root.height
            // Keep content aligned inside clipBox plus a subtle 6 px settle glide.
            y: (root.fromBottom ? -(root.height - root.revealH) : 0)
               + (Theme.reduceMotion ? 0 : (1 - root.progress) * (root.fromBottom ? 6 : -6))
        }
    }

    // Trailing phosphor afterglow behind the moving beam.
    Rectangle {
        visible: root.running && root.revealH > 4 && root.revealH < root.height - 2
        x: 6
        width: Math.max(0, root.width - 12)
        height: Math.min(20, root.revealH)
        y: root.fromBottom ? root.beamY : Math.max(0, root.beamY - height)
        gradient: Gradient {
            GradientStop {
                position: root.fromBottom ? 0.0 : 1.0
                color: Qt.rgba(root.activeBeam.r, root.activeBeam.g, root.activeBeam.b, 0.24)
            }
            GradientStop {
                position: root.fromBottom ? 1.0 : 0.0
                color: Qt.rgba(root.activeBeam.r, root.activeBeam.g, root.activeBeam.b, 0.0)
            }
        }
    }

    // Crisp leading raster beam with a subtle ivory core.
    Rectangle {
        visible: root.running && root.revealH > 2 && root.revealH < root.height - 1
        x: 6
        width: Math.max(0, root.width - 12)
        y: Math.max(0, Math.min(root.height - 2, root.beamY - (root.fromBottom ? 0 : 2)))
        height: 2
        color: root.activeBeam

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 0
            width: parent.width * 0.55
            height: 1
            color: Theme.ivory
            opacity: 0.65
        }
    }
}
