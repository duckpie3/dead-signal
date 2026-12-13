import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import qs.config
import qs.components
import qs.lock
import qs.services

// The login screen picture: wallpaper under a flat dim, the emblem, the account, the oscilloscope and
// a status line, with accounts and sessions to choose from and the power buttons in the corners.
// Every screen draws the same state; only the first one takes the keyboard.
FocusScope {
    id: root

    property bool takesInput: true

    focus: takesInput
    Component.onCompleted: if (takesInput) root.forceActiveFocus()

    readonly property string ph: GreeterState.phase
    readonly property bool opening: ph === "opening"
    readonly property bool granted: ph === "granted" || opening
    readonly property bool lockout: ph === "lockout"
    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real uiScale: Math.min(1.6, Math.max(1, height / 720))
    readonly property int ms: Theme.reduceMotion ? 0 : 1

    readonly property var stateText: ({
        boot: "Booting", idle: "Sign in", typing: "Sign in", checking: "Verifying", denied: "Denied",
        lockout: "Locked out", granted: "Starting", opening: "Starting"
    })
    readonly property color stateColor: ph === "checking" ? Theme.brass
        : (ph === "denied" || lockout) ? Theme.rust
        : granted ? Theme.sage
        : Theme.ash

    // ── Keys ──────────────────────────────────────────────
    //   type, Enter  sign in         Esc  clear
    //   Tab  next account            Shift+Tab  next session
    Keys.onPressed: event => {
        event.accepted = true;
        const k = event.key;
        if (GreeterState.demo && k === Qt.Key_Q && (event.modifiers & Qt.ControlModifier)) { Qt.quit(); return; }
        if (!GreeterState.typing) return;
        if (k === Qt.Key_Escape) GreeterState.clear();
        else if (k === Qt.Key_Return || k === Qt.Key_Enter) GreeterState.submit();
        else if (k === Qt.Key_Backspace) { LockTrace.backspace(); GreeterState.backspace(); }
        else if (k === Qt.Key_Tab) GreeterState.nextUser();
        else if (k === Qt.Key_Backtab) GreeterState.nextSession();
        else if (event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127
                 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            LockTrace.key(event.text.charCodeAt(0));
            GreeterState.type(event.text);
        } else if (k !== Qt.Key_Shift && k !== Qt.Key_Control && k !== Qt.Key_Alt && k !== Qt.Key_Meta
                 && k !== Qt.Key_CapsLock && k !== Qt.Key_AltGr && k !== Qt.Key_Super_L && k !== Qt.Key_Super_R)
            GreeterState.wake();
    }

    MouseArea {
        anchors.fill: parent
        onClicked: { GreeterState.wake(); if (root.takesInput) root.forceActiveFocus(); }
    }

    // ── Wallpaper under a flat dim ────────────────────────
    Rectangle { anchors.fill: parent; color: Theme.stage }
    Image {
        anchors.fill: parent
        asynchronous: true
        cache: false
        visible: status === Image.Ready
        source: "file://" + (Config.greeterWallpaper !== "" ? Config.greeterWallpaper : Themes.stateDir + "/wallpaper")
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(Math.max(root.width, root.height), Math.max(root.width, root.height))
    }
    Rectangle { anchors.fill: parent; color: Theme.dim(Config.lockDim) }

    // ── Frame ─────────────────────────────────────────────
    CornerMark { x: 24; y: 24 }
    CornerMark { x: root.width - 24 - width; y: 24; atRight: true }
    CornerMark { x: 24; y: root.height - 24 - height; atBottom: true }
    CornerMark { x: root.width - 24 - width; y: root.height - 24 - height; atRight: true; atBottom: true }

    Row {
        x: 52
        y: 36
        spacing: 8
        Rectangle { width: 6; height: 6; color: root.stateColor; anchors.verticalCenter: parent.verticalCenter }
        Lb { text: root.stateText[root.ph]; color: Theme.ash; anchors.verticalCenter: parent.verticalCenter }
    }

    // Top right: the date and a small dot clock.
    Row {
        x: root.width - 52 - width
        y: 32
        spacing: 12
        Lb {
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.ash
            text: Qt.formatDateTime(Time.date, "ddd · d MMM")
        }
        DotClock {
            anchors.verticalCenter: parent.verticalCenter
            text: Time.hhmm
        }
    }

    // ── Centre column, scaled up a little on big screens ──
    Item {
        x: root.cx
        y: root.cy
        scale: root.uiScale
        transformOrigin: Item.TopLeft

        Emblem {
            x: -width / 2
            y: -220
            pixel: 6
            gap: 3
        }

        Lb {
            x: -width / 2
            y: -156
            font.pixelSize: 11
            font.letterSpacing: 1.4
            color: Theme.ash
            text: GreeterState.host
        }

        Rectangle { x: -24; y: -122; width: 48; height: 1; color: Theme.steel }

        // The account.
        Row {
            x: -width / 2
            y: -84
            spacing: 14

            Item {
                width: 32
                height: 32
                anchors.verticalCenter: parent.verticalCenter
                Chamfer { anchors.fill: parent; cut: 5; fillColor: Theme.steel }
                Chamfer { anchors.fill: parent; anchors.margins: 1; cut: 4; fillColor: Theme.panel }
                Mono {
                    anchors.centerIn: parent
                    text: GreeterState.user.name.slice(0, 1).toUpperCase()
                    font.pixelSize: 14
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Txt { text: GreeterState.user.full !== "" ? GreeterState.user.full : GreeterState.user.name; font.pixelSize: 15; font.weight: Font.Medium }
                Mono {
                    text: GreeterState.user.name + (GreeterState.host !== "" ? "@" + GreeterState.host : "")
                    font.pixelSize: 10
                    color: Theme.dust
                }
            }

            Rectangle {
                visible: GreeterState.caps
                anchors.verticalCenter: parent.verticalCenter
                color: "transparent"
                border.width: 1
                border.color: Theme.rust
                implicitWidth: capsText.implicitWidth + 10
                implicitHeight: capsText.implicitHeight + 4
                width: implicitWidth
                height: implicitHeight
                Lb { id: capsText; anchors.centerIn: parent; text: "Caps"; color: Theme.rust }
            }
        }

        // The trace, one burst per key.
        Trace {
            x: -153
            y: -38
            opacity: root.lockout ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 220 * root.ms } }
        }

        // Lockout: a strip that drains, one segment per 1/24 of the wait.
        RowLayout {
            x: -153
            y: -13
            width: 306
            spacing: 2
            opacity: root.lockout ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 220 * root.ms } }

            Repeater {
                model: 24
                Rectangle {
                    required property int index
                    Layout.fillWidth: true
                    implicitHeight: 2
                    color: index < Math.ceil(GreeterState.lockLeft / GreeterState.lockTotal * 24) ? Theme.rust : Theme.steel
                }
            }
        }

        // Message line
        RowLayout {
            x: -153
            y: 21
            width: 306

            Lb {
                Layout.fillWidth: true
                text: root.ph === "checking" ? "Verifying"
                    : root.ph === "denied" ? "Access denied · attempt " + String(GreeterState.fails).padStart(2, "0")
                    : root.lockout ? "Locked out · " + String(Math.ceil(GreeterState.lockLeft / 1000)).padStart(2, "0") + " s"
                    : root.granted ? "Starting session"
                    : GreeterState.pw.length > 0 ? String(Math.min(GreeterState.pw.length, 99)).padStart(2, "0") + " · Enter to sign in"
                    : "Enter password"
                color: root.ph === "checking" ? Theme.brass
                     : (root.ph === "denied" || root.lockout) ? Theme.rust
                     : root.granted ? Theme.sage
                     : GreeterState.pw.length > 0 ? Theme.ash : Theme.dust
            }
            Keycap { visible: GreeterState.typing; key: "Esc"; label: "Clear" }
        }

        // Accounts, when there is more than one.
        Row {
            x: -width / 2
            y: 68
            spacing: 12
            visible: GreeterState.users.length > 1
            opacity: GreeterState.typing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 220 * root.ms } }

            Lb { text: "Account"; anchors.verticalCenter: parent.verticalCenter }
            Row {
                spacing: 1
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: GreeterState.users
                    Chip {
                        required property var modelData
                        required property int index
                        text: modelData.name
                        on: index === GreeterState.userIndex
                        onClicked: GreeterState.pickUser(index)
                    }
                }
            }
        }
    }

    // ── Bottom left: sessions ─────────────────────────────
    Row {
        x: 52
        y: root.height - 34 - height
        spacing: 12
        visible: GreeterState.sessions.length > 0

        Lb { text: "Session"; anchors.verticalCenter: parent.verticalCenter }
        Row {
            spacing: 1
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
                model: GreeterState.sessions
                Chip {
                    required property var modelData
                    required property int index
                    text: modelData.name
                    on: index === GreeterState.sessionIndex
                    onClicked: GreeterState.pickSession(index)
                }
            }
        }
    }

    // ── Bottom right: battery, layout, power ──────────────
    Lb {
        x: root.width - 52 - width
        y: root.height - 76 - height
        color: Theme.rust
        text: GreeterState.pconf === "reboot" ? "Reboot? click again"
            : GreeterState.pconf === "shutdown" ? "Shut down? click again"
            : GreeterState.pconf === "reboot!" ? "Rebooting"
            : GreeterState.pconf === "shutdown!" ? "Powering off"
            : ""
    }

    Row {
        id: corner
        x: root.width - 52 - width
        y: root.height - 30 - height
        spacing: 14

        readonly property var dev: UPower.displayDevice
        readonly property real pct: dev ? (dev.percentage > 1 ? dev.percentage : dev.percentage * 100) : 0
        readonly property bool showBat: !!dev && (dev.isLaptopBattery || dev.energyCapacity > 0)
        readonly property bool hypr: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== "" && Config.keyboardLayouts.length > 1

        Row {
            visible: corner.showBat
            spacing: 8
            anchors.verticalCenter: parent.verticalCenter
            SegMeter {
                anchors.verticalCenter: parent.verticalCenter
                count: 10
                filled: Math.ceil(corner.pct / 10)
                segH: 8
                onColor: corner.pct <= 10 ? Theme.rust : corner.pct <= 25 ? Theme.copper : Theme.sage
            }
            Mono { text: Math.round(corner.pct) + "%"; font.pixelSize: 10; color: Theme.ash; anchors.verticalCenter: parent.verticalCenter }
        }

        Rectangle { visible: corner.showBat && corner.hypr; width: 1; height: 10; color: Theme.steel; anchors.verticalCenter: parent.verticalCenter }

        // Keyboard layout (Hyprland only). Click cycles.
        Loader {
            active: corner.hypr
            visible: active
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Rectangle {
                color: "transparent"
                border.width: 1
                border.color: Theme.steel
                implicitWidth: layoutText.implicitWidth + 10
                implicitHeight: layoutText.implicitHeight + 4
                Lb { id: layoutText; anchors.centerIn: parent; text: HyprInfo.kbCode; color: Theme.ash }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: HyprInfo.nextLayout() }
            }
        }

        Rectangle { visible: corner.showBat || corner.hypr; width: 1; height: 10; color: Theme.steel; anchors.verticalCenter: parent.verticalCenter }

        ChamferButton {
            path: Icons.reboot
            color: GreeterState.pconf.indexOf("reboot") === 0 ? Theme.rust : Theme.ash
            onClicked: GreeterState.power("reboot")
        }
        ChamferButton {
            path: Icons.power
            color: GreeterState.pconf.indexOf("shutdown") === 0 ? Theme.rust : Theme.ash
            onClicked: GreeterState.power("shutdown")
        }
    }
}
