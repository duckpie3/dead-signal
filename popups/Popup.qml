import Quickshell
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components

// Base popup: a chamfered Dead Panel under the bar, right-aligned to its anchor cell.
// Closes on outside click (Hyprland focus grab) or Escape.
PopupWindow {
    id: root

    required property var bar              // the PanelWindow
    required property Item anchorItem      // the cell this popup hangs from
    property bool open: false
    property int panelWidth: 280
    property int extraHeight: 0
    // Optional constant Wayland surface height (avoids layout-polish race glitches during drawer animations).
    property real surfaceHeight: 0

    default property alias content: body.data

    signal dismissed()

    // Ensure the Wayland popup backing window is activated before giving QML focus to a field.
    function focusField(item) {
        if (root._backingWindow) root._backingWindow.requestActivate();
        if (item) item.forceActiveFocus();
    }

    anchor.item: root.anchorItem
    // Opens below a top bar, above a bottom bar.
    anchor.edges: (Config.barAtBottom ? Edges.Top : Edges.Bottom) | Edges.Right
    anchor.gravity: (Config.barAtBottom ? Edges.Top : Edges.Bottom) | Edges.Left
    anchor.margins.top: Config.barAtBottom ? 0 : 8
    anchor.margins.bottom: Config.barAtBottom ? 8 : 0

    visible: open || reveal.closing
    color: "transparent"
    implicitWidth: panelWidth
    implicitHeight: surfaceHeight > 0 ? Math.ceil(surfaceHeight) : Math.max(1, body.implicitHeight + 2 + extraHeight)
    mask: Region { item: reveal }

    HyprlandFocusGrab {
        windows: [root, root.bar]
        active: root.open
        onCleared: root.dismissed()
    }

    ScanReveal {
        id: reveal
        x: 0
        y: Config.barAtBottom ? Math.max(0, root.height - height) : 0
        width: root.width
        height: Math.max(1, body.implicitHeight + 2)
        active: root.open
        reverseOnClose: true
        fromBottom: Config.barAtBottom
        duration: Theme.reduceMotion ? 0 : 280
        closeDuration: Theme.reduceMotion ? 0 : 150
        focus: true
        Keys.onEscapePressed: root.dismissed()

        Chamfer {
            anchors.fill: parent
            cut: 8
            fillColor: Theme.steel
        }

        Chamfer {
            anchors.fill: parent
            anchors.margins: 1
            cut: 7
            fillColor: Theme.panel
        }

        ColumnLayout {
            id: body
            x: 1
            y: 1
            width: parent.width - 2
            spacing: 0
        }
    }
}
