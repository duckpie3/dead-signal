import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Exit-first calibrated friction overlay (One Sec + Goal Anchor + TypeOut).
// Renders above fullscreen windows on the focused monitor. Keyboard focus defaults immediately
// to [Enter] Return to Work; Escape always returns to work even while typing an override phrase.
PanelWindow {
    id: win

    required property var modelData
    screen: modelData

    readonly property bool shown: Pomodoro.frictionOpen && Pomodoro.promptMode === ""
        && (Hyprland.focusedMonitor === null || Hyprland.monitorFor(modelData) === Hyprland.focusedMonitor)

    visible: shown || panel.closing
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "deadsignal-focus-friction"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property int waitTotal: Config.focusFrictionDelaySeconds
    property int waitLeft: Config.focusFrictionDelaySeconds

    readonly property int modeIdx: Pomodoro.activeIntervention          // 0 = Pause, 1 = Anchor, 2 = TypeOut
    readonly property bool requiresTypeOut: modeIdx === 2
    readonly property string targetPhrase: Pomodoro.activeAffirmation
    readonly property string modeTag: "0" + (modeIdx + 1) + "/03 " + Pomodoro.interventionNames[modeIdx].toUpperCase()
    readonly property string reasonTag: Pomodoro.driftReason === "meta" ? "META TINKERING" : "DRIFT DETECTED"

    readonly property bool phraseMatched: typeInput.text.trim().toLowerCase() === targetPhrase.trim().toLowerCase()
    readonly property bool canOverride: waitLeft <= 0 && (!requiresTypeOut || phraseMatched)
    readonly property string returnTitle: {
        const lbl = Pomodoro.lastWorkLabel || "Work";
        return lbl.length > 26 ? lbl.slice(0, 25) + "…" : lbl;
    }

    // Color-coded rich text comparing typed input against the target affirmation phrase.
    readonly property string phraseRichHtml: {
        const tgt = win.targetPhrase;
        const typed = typeInput.text;
        function esc(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
        let matched = 0;
        let mismatchAt = -1;
        for (let i = 0; i < typed.length && i < tgt.length; i++) {
            if (typed[i].toLowerCase() === tgt[i].toLowerCase()) {
                if (mismatchAt < 0) matched = i + 1;
            } else {
                if (mismatchAt < 0) mismatchAt = i;
            }
        }
        if (mismatchAt >= 0) {
            return "<span style='color:" + Theme.sage + "'>" + esc(tgt.slice(0, mismatchAt)) + "</span>"
                 + "<span style='color:" + Theme.rust + ";text-decoration:underline'>" + esc(tgt.slice(mismatchAt, Math.min(tgt.length, typed.length))) + "</span>"
                 + "<span style='color:" + Theme.dust + "'>" + esc(tgt.slice(Math.min(tgt.length, typed.length))) + "</span>";
        }
        return "<span style='color:" + Theme.sage + "'>" + esc(tgt.slice(0, matched)) + "</span>"
             + "<span style='color:" + Theme.ash + "'>" + esc(tgt.slice(matched)) + "</span>";
    }

    onShownChanged: {
        if (shown) {
            win.waitTotal = Math.max(1, Pomodoro.activeDelaySeconds);
            win.waitLeft = win.waitTotal;
            typeInput.text = "";
            countdownTimer.restart();
            returnBtn.forceActiveFocus();
        } else {
            countdownTimer.stop();
        }
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        running: win.shown && win.waitLeft > 0
        onTriggered: win.waitLeft = Math.max(0, win.waitLeft - 1)
    }

    // Backdrop scrim — clicking outside returns cleanly to work (exit-first).
    Rectangle {
        anchors.fill: parent
        color: Theme.dim(0.66)
        opacity: win.shown ? 1 : 0
        Behavior on opacity {
            enabled: !Theme.reduceMotion
            NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: win.shown
        onClicked: Pomodoro.returnToWork()
    }

    ScanReveal {
        id: panel
        active: win.shown
        reverseOnClose: true
        duration: Theme.reduceMotion ? 0 : 260
        closeDuration: Theme.reduceMotion ? 0 : 140
        lineColor: Theme.copper
        width: 520
        height: body.implicitHeight + 2
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) * 0.36)

        // Swallow clicks inside the panel so only outside scrim clicks dismiss.
        MouseArea { anchors.fill: parent }

        Chamfer { anchors.fill: parent; cut: 10; fillColor: Theme.steel }
        Chamfer { anchors.fill: parent; anchors.margins: 1; cut: 9; fillColor: Theme.panel }

        // Copper alert beam along the top edge.
        Rectangle {
            x: 10
            y: 1
            width: parent.width - 12
            height: 2
            color: Theme.copper
        }

        ColumnLayout {
            id: body
            x: 1
            y: 1
            width: parent.width - 2
            spacing: 0

            // ── Header ────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.topMargin: 16
                Layout.bottomMargin: 12
                spacing: 10

                Rectangle { implicitWidth: 6; implicitHeight: 6; color: Theme.copper }
                Lb { text: win.reasonTag; color: Theme.copper }
                Rectangle { implicitWidth: 1; implicitHeight: 10; color: Theme.steel }
                Lb { text: win.modeTag; color: Theme.dust; Layout.fillWidth: true }
                Mono {
                    text: "SCORE " + Math.round(Pomodoro.focusScore)
                    font.pixelSize: 11
                    color: Pomodoro.focusScore < 70 ? Theme.copper : Theme.ash
                }
            }

            Divider {}

            // ── Detected distraction context ──────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.topMargin: 14
                Layout.bottomMargin: 12
                spacing: 10

                Rectangle {
                    color: Theme.bg
                    border.width: 1
                    border.color: Theme.steel
                    implicitWidth: appTag.implicitWidth + 12
                    implicitHeight: 20

                    Lb {
                        id: appTag
                        anchors.centerIn: parent
                        text: (Pomodoro.driftApp || "WINDOW").split(".").pop().toUpperCase().slice(0, 12)
                        color: Theme.copper
                    }
                }

                Txt {
                    Layout.fillWidth: true
                    text: Pomodoro.driftTitle || Pomodoro.driftApp || "Off-task window"
                    color: Theme.ash
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
            }

            // ── Active Goal Anchor Bay ────────────────────
            Item {
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.bottomMargin: 16
                implicitHeight: anchorCol.implicitHeight + 22

                Chamfer { anchors.fill: parent; cut: 6; fillColor: Theme.bg }
                Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.teal }

                ColumnLayout {
                    id: anchorCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Lb { text: Pomodoro.modeLabel(Pomodoro.mode).toUpperCase() + " GOAL"; color: Theme.teal }
                        Item { Layout.fillWidth: true }
                        Mono {
                            text: Pomodoro.fmt(Pomodoro.elapsedSec) + " ELAPSED"
                            font.pixelSize: 10
                            color: Theme.dust
                        }
                    }

                    Txt {
                        Layout.fillWidth: true
                        text: Pomodoro.currentGoal !== "" ? Pomodoro.currentGoal : "Stay with your active block"
                        color: Theme.ivory
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        visible: win.modeIdx === 1 || Pomodoro.lastWorkLabel !== ""
                        Layout.fillWidth: true
                        spacing: 6
                        Lb { text: "RETURN TARGET"; color: Theme.dust }
                        Mono {
                            Layout.fillWidth: true
                            text: Pomodoro.lastWorkLabel || "Previous window"
                            font.pixelSize: 10
                            color: Theme.ash
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // ── Primary Exit-First Button (Default Focus) ─
            Item {
                id: returnBtn
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.bottomMargin: 16
                implicitHeight: 44
                focus: true
                activeFocusOnTab: true

                scale: returnMouse.pressed ? 0.985 : 1.0
                Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuad } }

                Keys.onReturnPressed: Pomodoro.returnToWork()
                Keys.onEnterPressed: Pomodoro.returnToWork()
                Keys.onSpacePressed: Pomodoro.returnToWork()
                Keys.onEscapePressed: Pomodoro.returnToWork()
                Keys.onTabPressed: event => {
                    if (win.requiresTypeOut) typeInput.forceActiveFocus();
                    else if (win.canOverride) overrideBtn.forceActiveFocus();
                    event.accepted = true;
                }

                Chamfer {
                    anchors.fill: parent
                    cut: 6
                    fillColor: returnBtn.activeFocus ? Theme.ivory : Theme.sage
                    Behavior on fillColor { ColorAnimation { duration: Theme.animMs } }
                }
                Chamfer {
                    anchors.fill: parent
                    anchors.margins: 1
                    cut: 5
                    fillColor: returnMouse.containsMouse ? Qt.lighter(Theme.steel, 1.15) : Theme.steel
                    Behavior on fillColor { ColorAnimation { duration: Theme.animMs } }
                }
                Rectangle {
                    x: 7; y: 1; width: parent.width - 14; height: 2
                    color: Theme.sage
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Keycap { key: "ENTER"; label: "" }
                    Txt {
                        Layout.fillWidth: true
                        text: "Return to " + win.returnTitle
                        color: Theme.ivory
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    Mono {
                        text: "+1.0"
                        font.pixelSize: 11
                        color: Theme.sage
                    }
                }

                MouseArea {
                    id: returnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Pomodoro.returnToWork()
                }
            }

            Divider {}

            // ── Calibrated Override Gate (10s / 20s + TypeOut) ─
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.topMargin: 14
                Layout.bottomMargin: 16
                spacing: 10

                // Countdown progress bar.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Repeater {
                            model: 20
                            Rectangle {
                                required property int index
                                readonly property real frac: win.waitTotal > 0 ? (win.waitTotal - win.waitLeft) / win.waitTotal : 1
                                Layout.fillWidth: true
                                implicitHeight: 3
                                color: index < Math.floor(frac * 20) ? Theme.brass : Theme.steel
                                Behavior on color { ColorAnimation { duration: Theme.animMs } }
                            }
                        }
                    }

                    Mono {
                        Layout.preferredWidth: 46
                        horizontalAlignment: Text.AlignRight
                        font.pixelSize: 10
                        color: win.waitLeft > 0 ? Theme.brass : Theme.ash
                        text: win.waitLeft > 0 ? (String(win.waitLeft).padStart(2, "0") + "s") : "OPEN"
                    }
                }

                // TypeOut affirmation gate (repeat overrides or rotated intervention #3).
                ColumnLayout {
                    visible: win.requiresTypeOut
                    Layout.fillWidth: true
                    spacing: 8

                    Lb {
                        text: Pomodoro.overrideCount >= 1
                            ? "REPEAT OVERRIDE · TYPE PHRASE TO UNLOCK 5M PASS"
                            : "TYPE INTENTION PHRASE TO UNLOCK 5M PASS"
                        color: Theme.ash
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.RichText
                        text: win.phraseRichHtml
                        font.family: Theme.mono
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 34

                        Chamfer {
                            anchors.fill: parent
                            cut: 4
                            fillColor: typeInput.activeFocus ? Theme.ivory : Theme.steel
                        }
                        Chamfer {
                            anchors.fill: parent
                            anchors.margins: 1
                            cut: 3
                            fillColor: Theme.bg
                        }

                        TextInput {
                            id: typeInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.ivory
                            selectionColor: Theme.steel
                            selectedTextColor: Theme.ivory
                            font.family: Theme.mono
                            font.pixelSize: 12
                            clip: true
                            activeFocusOnTab: true

                            Text {
                                visible: typeInput.text === ""
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Type phrase above…"
                                color: Theme.dust
                                font: typeInput.font
                            }

                            Keys.onEscapePressed: Pomodoro.returnToWork()
                            Keys.onReturnPressed: if (win.canOverride) Pomodoro.grantOverride()
                            Keys.onEnterPressed: if (win.canOverride) Pomodoro.grantOverride()
                            Keys.onTabPressed: event => {
                                returnBtn.forceActiveFocus();
                                event.accepted = true;
                            }
                        }
                    }
                }

                // Footer row: Escape hint + calibrated override button.
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 10

                    Keycap { key: "ESC"; label: "Back to work" }
                    Item { Layout.fillWidth: true }

                    ActionButton {
                        id: overrideBtn
                        enabled: win.canOverride
                        opacity: enabled ? 1.0 : 0.42
                        label: win.waitLeft > 0
                            ? "Wait " + win.waitLeft + "s"
                            : "Continue anyway (" + Config.focusOverrideMinutes + "m)"
                        accent: Theme.brass
                        onClicked: if (win.canOverride) Pomodoro.grantOverride()
                    }
                }
            }
        }
    }
}
