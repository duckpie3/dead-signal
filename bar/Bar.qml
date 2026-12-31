import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.modules
import qs.popups
import qs.services

// One bar per screen. Transparent window; the visible bar is a chamfered shape inset by Theme.margin.
PanelWindow {
    id: root

    required property var modelData
    screen: modelData

    anchors {
        top: !Config.barAtBottom
        bottom: Config.barAtBottom
        left: true
        right: true
    }

    implicitHeight: Theme.barHeight + Theme.margin * 2
    color: "transparent"

    WlrLayershell.namespace: "deadsignal"
    WlrLayershell.keyboardFocus: root.popup !== "" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // Only the bar itself takes pointer input; the margin around it is click-through.
    mask: Region { item: frame }

    // Which popup is open: "", "telemetry", "notifs", "audio", "media", "display", "net", "bluetooth", "battery", "clock", "focus", "record", "tray", "session"
    property string popup: ""
    property var trayMenuItem: null
    property Item trayMenuAnchor: null
    function toggle(name) { popup = (popup === name) ? "" : name }
    function close(name) { if (popup === name) popup = "" }
    function toggleTrayMenu(item, anchorItem) {
        if (popup === "tray" && trayMenuItem === item) {
            popup = "";
            return;
        }
        trayMenuItem = item;
        trayMenuAnchor = anchorItem;
        popup = "tray";
    }

    Connections {
        target: Notifs
        function onOpenCenterRequested() {
            if (Hyprland.focusedMonitor === null || Hyprland.monitorFor(root.screen) === Hyprland.focusedMonitor) {
                root.popup = "notifs";
            }
        }
    }

    Connections {
        target: BarState
        function onPopupAction(action, name) {
            if (Hyprland.focusedMonitor === null || Hyprland.monitorFor(root.screen) === Hyprland.focusedMonitor) {
                if (action === "close") root.popup = "";
                else if (action === "open") root.popup = name;
                else if (action === "toggle") root.toggle(name);
            }
        }
    }

    Item {
        id: frame
        x: Theme.margin
        y: Theme.margin
        width: root.width - Theme.margin * 2
        height: Theme.barHeight

        // 1 px Cold Steel edge, then the Void body inside it.
        Chamfer {
            anchors.fill: parent
            cut: Theme.barCut
            fillColor: Theme.steel
        }
        Chamfer {
            anchors.fill: parent
            anchors.margins: 1
            cut: Theme.barCut - 1
            fillColor: Theme.bg
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 4
            spacing: 16

            // ── Left: navigation ──────────────────────────
            RowLayout {
                spacing: Theme.gap

                Cell {
                    hPad: 6
                    interactive: true
                    active: LauncherState.open
                    onClicked: m => LauncherState.toggle()
                    Emblem {}
                }

                Workspaces { screen: root.screen }

                Cell {
                    flat: true
                    spacing: 6
                    Lb { text: "LYT" }
                    Mono {
                        text: HyprInfo.tiling.toUpperCase()
                        color: Theme.ash
                    }
                }
            }

            // ── Center: window title, then now playing ────
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                WindowTitle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }

                Rectangle {
                    visible: mediaCell.visible
                    implicitWidth: 1
                    implicitHeight: 16
                    color: Theme.steel
                }

                MediaCell {
                    id: mediaCell
                    active: root.popup === "media"
                    onToggle: root.toggle("media")
                }
            }

            // ── Right: telemetry ──────────────────────────
            RowLayout {
                spacing: Theme.gap

                Telemetry {
                    id: telemetryCell
                    active: root.popup === "telemetry"
                    onToggle: root.toggle("telemetry")
                }

                AudioCell {
                    id: audioCell
                    active: root.popup === "audio"
                    onToggle: root.toggle("audio")
                }

                StatusCluster {
                    id: cluster
                    activePopup: root.popup
                    onToggleDisplay: root.toggle("display")
                    onToggleBluetooth: root.toggle("bluetooth")
                    onToggleNet: root.toggle("net")
                }

                BatteryCell {
                    id: batteryCell
                    active: root.popup === "battery"
                    onToggle: root.toggle("battery")
                }

                KeyboardCell {}

                TrayCell {
                    id: trayCell
                    bar: root
                    activeItem: root.popup === "tray" ? root.trayMenuItem : null
                    onMenuRequested: (item, anchorItem) => root.toggleTrayMenu(item, anchorItem)
                }

                NotifCell {
                    id: notifCell
                    active: root.popup === "notifs"
                    onToggle: root.toggle("notifs")
                }

                RecordCell {
                    id: recordCell
                    active: root.popup === "record"
                    onToggle: root.toggle("record")
                }

                PomodoroCell {
                    id: focusCell
                    active: root.popup === "focus"
                    onToggle: root.toggle("focus")
                }

                ClockCell {
                    id: clockCell
                    active: root.popup === "clock"
                    onToggle: root.toggle("clock")
                }

                SessionCell {
                    id: sessionCell
                    active: root.popup === "session"
                    onToggle: root.toggle("session")
                }
            }
        }

        // Boot & theme-change horizontal raster sweep across the bar.
        Item {
            id: barSweep
            anchors.fill: parent
            anchors.margins: 1
            clip: true
            z: 50

            property real pos: -0.2
            readonly property bool active: sweepAnim.running

            function trigger() {
                if (Theme.reduceMotion) return;
                sweepAnim.restart();
            }

            Component.onCompleted: trigger()

            Connections {
                target: Themes
                function onCurrentChanged() { barSweep.trigger() }
            }

            NumberAnimation {
                id: sweepAnim
                target: barSweep
                property: "pos"
                from: -0.05
                to: 1.05
                duration: 560
                easing.type: Easing.OutCubic
            }

            Rectangle {
                visible: barSweep.active
                y: 0
                height: parent.height
                width: 64
                x: barSweep.pos * parent.width - width
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(Theme.brass.r, Theme.brass.g, Theme.brass.b, 0.0) }
                    GradientStop { position: 1.0; color: Qt.rgba(Theme.brass.r, Theme.brass.g, Theme.brass.b, 0.22) }
                }
            }

            Rectangle {
                visible: barSweep.active
                y: 0
                height: parent.height
                width: 2
                x: barSweep.pos * parent.width
                color: Theme.brass
                opacity: 0.85
            }
        }
    }

    // ── Popups ────────────────────────────────────────────
    TelemetryPopup {
        bar: root
        anchorItem: telemetryCell
        open: root.popup === "telemetry"
        onDismissed: root.close("telemetry")
    }

    AudioPopup {
        bar: root
        anchorItem: audioCell
        open: root.popup === "audio"
        onDismissed: root.close("audio")
    }

    MediaPopup {
        bar: root
        anchorItem: mediaCell
        open: root.popup === "media"
        onDismissed: root.close("media")
    }

    DisplayPopup {
        bar: root
        anchorItem: cluster.brightItem
        open: root.popup === "display"
        onDismissed: root.close("display")
    }

    BluetoothPopup {
        bar: root
        anchorItem: cluster.btItem
        open: root.popup === "bluetooth"
        onDismissed: root.close("bluetooth")
    }

    NetPopup {
        bar: root
        anchorItem: cluster.netItem
        open: root.popup === "net"
        onDismissed: root.close("net")
    }

    BatteryPopup {
        bar: root
        anchorItem: batteryCell
        open: root.popup === "battery"
        onDismissed: root.close("battery")
    }

    NotifPopup {
        bar: root
        anchorItem: notifCell
        open: root.popup === "notifs"
        onDismissed: root.close("notifs")
    }

    CalendarPopup {
        bar: root
        anchorItem: clockCell
        open: root.popup === "clock"
        onDismissed: root.close("clock")
        onOpenFocus: root.popup = "focus"
    }

    // Hangs from the cell while a timer exists, otherwise from the clock.
    PomodoroPopup {
        bar: root
        anchorItem: Pomodoro.active ? focusCell : clockCell
        open: root.popup === "focus"
        onDismissed: root.close("focus")
    }

    RecordPopup {
        bar: root
        anchorItem: recordCell
        open: root.popup === "record"
        onDismissed: root.close("record")
    }

    TrayMenuPopup {
        bar: root
        anchorItem: root.trayMenuAnchor || trayCell
        trayItem: root.trayMenuItem
        open: root.popup === "tray" && root.trayMenuItem !== null
        onDismissed: root.close("tray")
    }

    SessionPopup {
        bar: root
        anchorItem: sessionCell
        open: root.popup === "session"
        onDismissed: root.close("session")
    }
}
