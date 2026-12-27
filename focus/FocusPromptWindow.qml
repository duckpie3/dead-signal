import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Centered keyboard-driven capture overlay serving three behavioral moments:
//   - "start"   : Micro-Start Ignition / Pomodoro / Flowtime launch (pre-filled with Ready-to-Resume)
//   - "close"   : Ready-to-Resume 1-line next-step capture before break or stop
//   - "offload" : 2-second Thought Offload scratchpad without leaving your workspace
PanelWindow {
    id: win

    required property var modelData
    screen: modelData

    readonly property string mode: Pomodoro.promptMode
    readonly property bool shown: mode !== ""
        && (Hyprland.focusedMonitor === null || Hyprland.monitorFor(modelData) === Hyprland.focusedMonitor)

    visible: shown || panel.closing
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "deadsignal-focus-prompt"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property string selectedMode: Pomodoro.cfg.mode || Config.focusDefaultMode
    readonly property var startModes: [
        { id: "ignition", label: "Ignition", sub: Pomodoro.cfg.ignition + "m" },
        { id: "pomodoro", label: "Pomodoro", sub: Pomodoro.cfg.focus + "m" },
        { id: "flow",     label: "Flowtime", sub: "∞" }
    ]

    readonly property color accent: {
        if (mode === "close") return Theme.brass;
        if (mode === "offload") return Theme.teal;
        if (selectedMode === "ignition") return Theme.sage;
        if (selectedMode === "flow") return Theme.teal;
        return Theme.rust;
    }

    readonly property var recentOffloads: Pomodoro.offloads.filter(o => !o.done).slice(0, 4)

    function cycleStartMode(dir) {
        const ids = ["ignition", "pomodoro", "flow"];
        const i = (ids.indexOf(win.selectedMode) + dir + ids.length) % ids.length;
        win.selectedMode = ids[i];
    }

    function submitPrimary(shift) {
        if (win.mode === "start") {
            Pomodoro.startSession(input.text, win.selectedMode);
        } else if (win.mode === "close") {
            Pomodoro.commitClosure(input.text, shift ? "stop" : "break");
        } else if (win.mode === "offload") {
            if (input.text.trim() !== "") {
                Pomodoro.addOffload(input.text);
                input.text = "";
                if (!shift) Pomodoro.closePrompt();
            } else {
                Pomodoro.closePrompt();
            }
        }
    }

    onShownChanged: {
        if (shown) {
            if (win.mode === "start") {
                win.selectedMode = Pomodoro.promptInitMode || Pomodoro.cfg.mode || Config.focusDefaultMode;
                input.text = Pomodoro.resumeNote !== "" ? Pomodoro.resumeNote : "";
                input.forceActiveFocus();
                if (input.text !== "") input.selectAll();
            } else {
                input.text = "";
                input.forceActiveFocus();
            }
        }
    }

    onModeChanged: {
        if (shown) {
            if (mode === "start") {
                win.selectedMode = Pomodoro.promptInitMode || Pomodoro.cfg.mode || Config.focusDefaultMode;
                input.text = Pomodoro.resumeNote !== "" ? Pomodoro.resumeNote : "";
                if (input.text !== "") input.selectAll();
            } else {
                input.text = "";
            }
            input.forceActiveFocus();
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.dim(0.42)
        opacity: win.shown ? 1 : 0
        Behavior on opacity {
            enabled: !Theme.reduceMotion
            NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: win.shown
        onClicked: Pomodoro.closePrompt()
    }

    ScanReveal {
        id: panel
        active: win.shown
        reverseOnClose: true
        duration: Theme.reduceMotion ? 0 : 250
        closeDuration: Theme.reduceMotion ? 0 : 140
        lineColor: win.accent
        width: 540
        height: body.implicitHeight + 2
        x: Math.round((parent.width - width) / 2)
        y: Math.round(parent.height * 0.24)

        MouseArea { anchors.fill: parent }

        Chamfer { anchors.fill: parent; cut: 10; fillColor: Theme.steel }
        Chamfer { anchors.fill: parent; anchors.margins: 1; cut: 9; fillColor: Theme.panel }

        Rectangle {
            x: 10
            y: 1
            width: parent.width - 12
            height: 2
            color: win.accent
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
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
                Layout.leftMargin: 16
                Layout.rightMargin: 12
                Layout.topMargin: 14
                Layout.bottomMargin: 12
                spacing: 10

                Rectangle { implicitWidth: 6; implicitHeight: 6; color: win.accent }
                Lb {
                    text: win.mode === "close" ? "READY-TO-RESUME CLOSURE"
                        : win.mode === "offload" ? "THOUGHT OFFLOAD"
                        : "DEEP FOCUS · START"
                    color: Theme.ivory
                }
                Item { Layout.fillWidth: true }
                Mono {
                    font.pixelSize: 10
                    color: Theme.dust
                    text: win.mode === "close"
                        ? Pomodoro.fmt(Pomodoro.elapsedSec) + " FOCUSED · " + Pomodoro.comebacksToday + " COMEBACKS"
                        : win.mode === "offload"
                            ? String(Pomodoro.openOffloadCount).padStart(2, "0") + " OPEN"
                            : Pomodoro.daysReturned + "D RETURNED"
                }
                IconButton {
                    path: Icons.close
                    onClicked: Pomodoro.closePrompt()
                }
            }

            // ── Mode selector (Start mode only) ───────────
            RowLayout {
                visible: win.mode === "start"
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 12
                spacing: 1

                Repeater {
                    model: win.startModes
                    Item {
                        id: mtab
                        required property var modelData
                        readonly property bool on: win.selectedMode === modelData.id

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: 30

                        Rectangle {
                            anchors.fill: parent
                            color: mtab.on ? Theme.steel : (mtMouse.containsMouse ? Theme.panel : Theme.bg)
                            Behavior on color { ColorAnimation { duration: Theme.animMs } }
                        }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: mtab.on ? parent.width : 0
                            height: 2
                            color: mtab.modelData.id === "ignition" ? Theme.sage
                                : mtab.modelData.id === "flow" ? Theme.teal
                                : Theme.rust
                            Behavior on width { NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
                        }
                        Row {
                            anchors.centerIn: parent
                            spacing: 7
                            Lb {
                                text: mtab.modelData.label
                                color: mtab.on || mtMouse.containsMouse ? Theme.ivory : Theme.dust
                            }
                            Mono {
                                text: mtab.modelData.sub
                                font.pixelSize: 10
                                color: Theme.dust
                            }
                        }
                        MouseArea {
                            id: mtMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                win.selectedMode = mtab.modelData.id;
                                input.forceActiveFocus();
                            }
                        }
                    }
                }
            }

            // ── Ready-to-Resume preview chip (Start mode) ─
            Item {
                visible: win.mode === "start" && Pomodoro.resumeNote !== ""
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 10
                implicitHeight: resumeRow.implicitHeight + 14

                Chamfer { anchors.fill: parent; cut: 4; fillColor: Theme.bg }
                Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.brass }

                RowLayout {
                    id: resumeRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 8

                    Lb { text: "RESUME"; color: Theme.brass }
                    Txt {
                        Layout.fillWidth: true
                        text: Pomodoro.resumeNote
                        color: Theme.ash
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        input.text = Pomodoro.resumeNote;
                        input.cursorPosition = input.text.length;
                        input.forceActiveFocus();
                    }
                }
            }

            // ── Closure guidance copy (Close mode) ────────
            Txt {
                visible: win.mode === "close"
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 10
                text: "Log the exact next concrete step (file, failing test, or function) so your brain can disengage cleanly."
                color: Theme.ash
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            // ── Main single-line TextInput ────────────────
            Item {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 14
                implicitHeight: 44

                Chamfer { anchors.fill: parent; cut: 6; fillColor: input.activeFocus ? win.accent : Theme.steel }
                Chamfer { anchors.fill: parent; anchors.margins: 1; cut: 5; fillColor: Theme.bg }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Glyph {
                        path: win.mode === "close" ? Icons.check
                            : win.mode === "offload" ? Icons.note
                            : win.selectedMode === "ignition" ? Icons.zap
                            : Icons.tomato
                        size: 16
                        color: win.accent
                    }

                    TextInput {
                        id: input
                        Layout.fillWidth: true
                        color: Theme.ivory
                        selectionColor: Theme.steel
                        selectedTextColor: Theme.ivory
                        font.family: Theme.mono
                        font.pixelSize: 14
                        clip: true
                        focus: true

                        cursorDelegate: Rectangle {
                            width: 2
                            color: win.accent
                            SequentialAnimation on opacity {
                                running: win.shown && !Theme.reduceMotion
                                loops: Animation.Infinite
                                NumberAnimation { from: 1.0; to: 0.25; duration: 520; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.25; to: 1.0; duration: 520; easing.type: Easing.InOutSine }
                            }
                        }

                        Text {
                            visible: input.text === ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.mode === "close"
                                ? "Next concrete step (e.g. parser.rs:142 fix edge case)…"
                                : win.mode === "offload"
                                    ? "Dump intrusive thought and return immediately…"
                                    : win.selectedMode === "ignition"
                                        ? "Tiny 3-min entry step (open file, write stub)…"
                                        : "Single concrete goal for this block…"
                            color: Theme.dust
                            font: input.font
                        }

                        Keys.onPressed: event => {
                            const shift = !!(event.modifiers & Qt.ShiftModifier);
                            if (event.key === Qt.Key_Escape) {
                                Pomodoro.closePrompt();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                win.submitPrimary(shift);
                                event.accepted = true;
                            } else if (win.mode === "start" && event.key === Qt.Key_Tab) {
                                win.cycleStartMode(1);
                                event.accepted = true;
                            } else if (win.mode === "start" && event.key === Qt.Key_Backtab) {
                                win.cycleStartMode(-1);
                                event.accepted = true;
                            }
                        }
                    }
                }
            }

            // ── Recent open thoughts (Offload mode) ───────
            ColumnLayout {
                visible: win.mode === "offload" && win.recentOffloads.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 12
                spacing: 4

                Lb { text: "RECENT OPEN THOUGHTS"; color: Theme.dust; Layout.bottomMargin: 2 }

                Repeater {
                    model: win.recentOffloads

                    Item {
                        id: orow
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 28

                        Rectangle {
                            anchors.fill: parent
                            color: omouse.containsMouse ? Theme.steel : Theme.bg
                            opacity: omouse.containsMouse ? 0.85 : 0.65
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 8

                            Glyph { path: Icons.check; size: 12; color: omouse.containsMouse ? Theme.sage : Theme.dust }
                            Txt {
                                Layout.fillWidth: true
                                text: orow.modelData.text
                                color: Theme.ash
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            Mono {
                                text: Notifs.ago(orow.modelData.ts)
                                font.pixelSize: 9
                                color: Theme.dust
                            }
                        }

                        MouseArea {
                            id: omouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Pomodoro.toggleOffload(orow.modelData.id)
                        }
                    }
                }
            }

            // ── Footer Strip ──────────────────────────────
            Item {
                Layout.fillWidth: true
                implicitHeight: 40

                Chamfer { anchors.fill: parent; cutTL: 0; cutBR: 9; fillColor: Theme.bg }
                Rectangle { width: parent.width; height: 1; color: Theme.steel }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12

                    Keycap {
                        key: "ENTER"
                        label: win.mode === "close"
                            ? ("Break " + (Pomodoro.mode === "flow" ? Pomodoro.flowBreakMinutes : Pomodoro.cfg[Pomodoro.nextPhase]) + "m")
                            : win.mode === "offload" ? "Save & back"
                            : "Lock in"
                    }
                    Keycap {
                        visible: win.mode === "start"
                        key: "TAB"
                        label: "Mode"
                    }
                    Keycap {
                        visible: win.mode === "close"
                        key: "SHIFT+↵"
                        label: "Save & stop"
                    }
                    Keycap {
                        visible: win.mode === "offload"
                        key: "SHIFT+↵"
                        label: "Add more"
                    }

                    Item { Layout.fillWidth: true }

                    ActionButton {
                        visible: win.mode === "close"
                        label: "Skip note"
                        onClicked: Pomodoro.commitClosure("", Pomodoro.pendingCloseAction)
                    }
                    ActionButton {
                        label: win.mode === "close" ? "Save & Break"
                            : win.mode === "offload" ? "Capture"
                            : "Lock In"
                        primary: true
                        accent: win.accent
                        onClicked: win.submitPrimary(false)
                    }
                }
            }
        }
    }
}
