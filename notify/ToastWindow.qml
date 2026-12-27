import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services

// Toast stack, top right of the focused monitor, just clear of the bar when it is at the top.
PanelWindow {
    id: win

    required property var modelData
    screen: modelData

    visible: (Notifs.toasts.length > 0 || Capture.toast !== null || Notifs.digestToast !== null)
        && (Hyprland.focusedMonitor === null || Hyprland.monitorFor(modelData) === Hyprland.focusedMonitor)

    anchors {
        top: true
        bottom: true
        right: true
    }
    margins {
        top: Config.barAtBottom ? Theme.margin : Theme.barHeight + Theme.margin * 2 + 8
        bottom: Config.barAtBottom ? Theme.barHeight + Theme.margin * 2 + 8 : Theme.margin
        right: Theme.margin
    }

    implicitWidth: 360
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "deadsignal-toasts"
    WlrLayershell.layer: WlrLayer.Overlay
    // Keep the Wayland layer surface at a constant full height so closing a toast never
    // triggers Hyprland buffer-resize squishing; only the visible toast stack takes input.
    mask: Region { item: stack }

    ColumnLayout {
        id: stack
        x: 0
        y: 0
        width: parent.width
        spacing: 8

        // Screenshot and colour results sit on top of the notifications.
        CaptureToast {}

        // Released notification digest banner.
        DigestToast {}

        Repeater {
            model: ScriptModel {
                values: Notifs.toasts
            }

            ToastCard {
                required property var modelData
                rec: modelData
            }
        }
    }
}
