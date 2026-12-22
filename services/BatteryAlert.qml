pragma Singleton

import Quickshell
import Quickshell.Services.UPower
import QtQuick
import qs.config

// Sends low and critical desktop notifications while discharging on battery.
// Each tier fires once per discharge cycle (reset when charging or well above the threshold).
Singleton {
    id: root

    readonly property var dev: UPower.displayDevice
    readonly property bool hasBattery: !!dev && (dev.isLaptopBattery || dev.energyCapacity > 0)
    readonly property real pct: dev ? (dev.percentage > 1 ? dev.percentage : dev.percentage * 100) : 0
    readonly property bool charging: !!dev && (dev.state === UPowerDeviceState.Charging
                                              || dev.state === UPowerDeviceState.PendingCharge
                                              || dev.state === UPowerDeviceState.FullyCharged)
    readonly property bool discharging: !!dev && (dev.state === UPowerDeviceState.Discharging
                                                 || dev.state === UPowerDeviceState.PendingDischarge
                                                 || dev.state === UPowerDeviceState.Empty
                                                 || (dev.state === UPowerDeviceState.Unknown && UPower.onBattery))

    property bool ready: false
    property bool warnedLow: false
    property bool warnedCrit: false

    function fmtLeft(sec) {
        if (!sec || sec <= 0) return "";
        const h = Math.floor(sec / 3600);
        const m = Math.floor((sec % 3600) / 60);
        if (h > 0) return h + "h " + String(m).padStart(2, "0") + "m remaining";
        if (m > 0) return m + "m remaining";
        return "Less than 1m remaining";
    }

    function send(urgency, icon, title, body) {
        Quickshell.execDetached(["notify-send", "-a", "Battery", "-u", urgency, "-i", icon, title, body]);
    }

    function check() {
        if (!root.ready || !Config.batteryAlertEnabled || !root.hasBattery || !root.dev.ready) return;

        const level = Math.round(root.pct);
        const critAt = Config.batteryCriticalPercent;
        const lowAt = Math.max(critAt, Config.batteryLowPercent);

        if (root.charging) {
            root.warnedLow = false;
            root.warnedCrit = false;
            return;
        }
        if (!root.discharging) return;

        // Hysteresis so minor sensor jitter doesn't re-trigger the same alert.
        if (root.pct > lowAt + 3) root.warnedLow = false;
        if (root.pct > critAt + 3) root.warnedCrit = false;

        const left = root.fmtLeft(root.dev.timeToEmpty);
        if (root.pct <= critAt && !root.warnedCrit) {
            root.warnedCrit = true;
            root.warnedLow = true;
            root.send("critical", "battery-caution-symbolic",
                "Battery critical · " + level + "%",
                left !== "" ? left + " · plug in now" : "Plug in your charger now");
        } else if (root.pct <= lowAt && !root.warnedLow) {
            root.warnedLow = true;
            root.send("normal", "battery-low-symbolic",
                "Battery low · " + level + "%",
                left !== "" ? left : "Consider plugging in soon");
        }
    }

    // Brief startup delay so the notification server is registered before any initial alert fires.
    Timer {
        interval: 2500
        running: true
        onTriggered: {
            root.ready = true;
            root.check();
        }
    }

    Connections {
        target: root.dev
        function onPercentageChanged() { root.check(); }
        function onStateChanged() { root.check(); }
        function onReadyChanged() { root.check(); }
    }

    Connections {
        target: UPower
        function onOnBatteryChanged() { root.check(); }
    }
}
