import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Centered keyboard-driven capture overlay serving three behavioral moments:
//   - "start"   : Micro-Start Ignition / Pomodoro / Flowtime launch with Today task picker
//   - "close"   : Ready-to-Resume 1-line next-step capture (+ optional "Mark task done")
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
    property int taskSel: 0
    property bool markDone: false

    readonly property var startModes: [
        { id: "ignition", label: "Ignition", sub: Pomodoro.cfg.ignition + "m" },
        { id: "pomodoro", label: "Pomodoro", sub: Pomodoro.cfg.focus + "m" },
        { id: "flow",     label: "Flowtime", sub: "∞" }
    ]

    readonly property var todayList: Pomodoro.todayTasks
    readonly property int safeTaskSel: Math.min(taskSel, Math.max(0, todayList.length - 1))
    readonly property bool hasTodayTasks: todayList.length > 0
    readonly property var recentOffloads: Pomodoro.offloads.filter(o => !o.done).slice(0, 4)

    readonly property color accent: {
        if (mode === "close") return Theme.brass;
        if (mode === "offload") return Theme.teal;
        if (selectedMode === "ignition") return Theme.sage;
        if (selectedMode === "flow") return Theme.teal;
        return Theme.rust;
    }

    function cycleStartMode(dir) {
        const ids = ["ignition", "pomodoro", "flow"];
        const i = (ids.indexOf(win.selectedMode) + dir + ids.length) % ids.length;
        win.selectedMode = ids[i];
    }

    function submitPrimary(shift) {
        if (win.mode === "start") {
            const typed = input.text.trim();
            if (typed !== "") {
                // If typed matches a Today task title, link it; otherwise add to Today and launch.
                for (let i = 0; i < win.todayList.length; i++) {
                    if (win.todayList[i].title.toLowerCase() === typed.toLowerCase()) {
                        Pomodoro.startTask(win.todayList[i].id, win.selectedMode);
                        return;
                    }
                }
                const newId = Pomodoro.addTask(typed, "today");
                if (newId) Pomodoro.startTask(newId, win.selectedMode);
                else Pomodoro.startSession(typed, win.selectedMode, "");
            } else if (win.hasTodayTasks) {
                Pomodoro.startTask(win.todayList[win.safeTaskSel].id, win.selectedMode);
            } else {
                Pomodoro.startSession(Pomodoro.resumeNote || "", win.selectedMode, "");
            }
        } else if (win.mode === "close") {
            Pomodoro.commitClosure(input.text, shift ? "stop" : "break", win.markDone);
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

    function syncForOpen() {
        win.taskSel = 0;
        win.markDone = false;
        if (win.mode === "start") {
            win.selectedMode = Pomodoro.promptInitMode || Pomodoro.cfg.mode || Config.focusDefaultMode;
            // When Today tasks exist, leave input blank so Enter launches task #1 immediately
            // (or user can type a fresh task right away).
            input.text = (!win.hasTodayTasks && Pomodoro.resumeNote !== "") ? Pomodoro.resumeNote : "";
            input.forceActiveFocus();
            if (input.text !== "") input.selectAll();
        } else {
            input.text = "";
            input.forceActiveFocus();
        }
    }

    onShownChanged: if (shown) syncForOpen()
    onModeChanged: if (shown) syncForOpen()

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
        width: 560
        height: body.implicitHeight + 2
        x: Math.round((parent.width - width) / 2)
        y: Math.round(parent.height * 0.22)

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
                Layout.leftMargin: 18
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
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.bottomMargin: 12
                spacing: 6

                Repeater {
                    model: win.startModes
                    ModeTab {
                        required property var modelData

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: 34
                        cut: 5
                        label: modelData.label
                        sub: modelData.sub
                        active: win.selectedMode === modelData.id
                        accent: modelData.id === "ignition" ? Theme.sage
                              : modelData.id === "flow" ? Theme.teal
                              : Theme.rust
                        onClicked: {
                            win.selectedMode = modelData.id;
                            input.forceActiveFocus();
                        }
                    }
                }
            }

            // ── Ready-to-Resume chip (only when no Today tasks exist) ─
            Item {
                visible: win.mode === "start" && !win.hasTodayTasks && Pomodoro.resumeNote !== ""
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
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
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.bottomMargin: 10
                text: win.markDone
                    ? "Task will be marked complete — press Enter to take your break."
                    : "Log the exact next concrete step (file, failing test, or function) so your brain can disengage cleanly."
                color: win.markDone ? Theme.sage : Theme.ash
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            // ── Main single-line TextInput ────────────────
            Item {
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.bottomMargin: 12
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
                                ? (win.markDone ? "Optional note (task marked complete)…" : "Next concrete step (e.g. parser.rs:142 fix edge case)…")
                                : win.mode === "offload"
                                    ? "Dump intrusive thought and return immediately…"
                                    : win.hasTodayTasks
                                        ? "Enter launches selected Today task · or type a new task…"
                                        : win.selectedMode === "ignition"
                                            ? "Tiny 3-min entry step (open file, write stub)…"
                                            : "Single concrete goal for this block…"
                            color: Theme.dust
                            font: input.font
                        }

                        Keys.onPressed: event => {
                            const shift = !!(event.modifiers & Qt.ShiftModifier);
                            const ctrl = !!(event.modifiers & Qt.ControlModifier);
                            const alt = !!(event.modifiers & Qt.AltModifier);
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
                            } else if (win.mode === "start" && win.hasTodayTasks && (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N))) {
                                win.taskSel = (win.safeTaskSel + 1) % win.todayList.length;
                                event.accepted = true;
                            } else if (win.mode === "start" && win.hasTodayTasks && (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_P))) {
                                win.taskSel = (win.safeTaskSel + win.todayList.length - 1) % win.todayList.length;
                                event.accepted = true;
                            } else if (win.mode === "start" && alt && event.key >= Qt.Key_1 && event.key <= Qt.Key_3) {
                                const idx = event.key - Qt.Key_1;
                                if (idx < win.todayList.length) Pomodoro.startTask(win.todayList[idx].id, win.selectedMode);
                                event.accepted = true;
                            } else if (win.mode === "close" && ctrl && event.key === Qt.Key_D && Pomodoro.activeTask !== null) {
                                win.markDone = !win.markDone;
                                event.accepted = true;
                            }
                        }
                    }
                }
            }

            // ── Today Task Picker (Start mode) ────────────
            ColumnLayout {
                visible: win.mode === "start" && win.hasTodayTasks
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.bottomMargin: 14
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    Lb { text: "TODAY QUEUE · ↑↓ SELECT · ENTER TO LOCK IN"; color: Theme.dust; Layout.fillWidth: true }
                    ActionButton {
                        visible: win.todayList.length >= 2
                        label: "Tie-break"
                        accent: win.accent
                        onClicked: Pomodoro.tieBreakStart(win.selectedMode)
                    }
                }

                Repeater {
                    model: win.todayList

                    Item {
                        id: strow
                        required property var modelData
                        required property int index
                        readonly property bool sel: input.text.trim() === "" && win.safeTaskSel === index
                        readonly property bool hasResume: !!(modelData.resumeStep && modelData.resumeStep !== "")

                        Layout.fillWidth: true
                        implicitHeight: hasResume ? 48 : 38

                        Chamfer {
                            anchors.fill: parent
                            cut: 4
                            fillColor: (strow.sel || stMouse.containsMouse) ? Theme.steel : Theme.bg
                            Behavior on fillColor { ColorAnimation { duration: Theme.animMs } }
                        }
                        Rectangle {
                            visible: strow.sel
                            x: 0; y: 0; width: 2; height: parent.height
                            color: win.accent
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Mono {
                                text: "0" + (strow.index + 1)
                                font.pixelSize: 10
                                color: strow.sel ? win.accent : Theme.dust
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 2
                                Txt {
                                    Layout.fillWidth: true
                                    text: strow.modelData.title
                                    font.pixelSize: 13
                                    font.weight: strow.sel ? Font.Medium : Font.Normal
                                    color: strow.sel ? Theme.ivory : Theme.ash
                                    elide: Text.ElideRight
                                }
                                Lb {
                                    visible: strow.hasResume
                                    Layout.fillWidth: true
                                    text: "NEXT · " + strow.modelData.resumeStep
                                    color: Theme.brass
                                    elide: Text.ElideRight
                                }
                            }
                            Glyph {
                                path: Icons.play
                                size: 11
                                color: strow.sel ? win.accent : Theme.dust
                            }
                        }

                        MouseArea {
                            id: stMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: win.taskSel = strow.index
                            onClicked: Pomodoro.startTask(strow.modelData.id, win.selectedMode)
                        }
                    }
                }
            }

            // ── Mark Task Done toggle (Close mode when linked to a task) ─
            Item {
                visible: win.mode === "close" && Pomodoro.activeTask !== null
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.bottomMargin: 14
                implicitHeight: 36

                Chamfer {
                    anchors.fill: parent
                    cut: 4
                    fillColor: win.markDone ? Theme.steel : Theme.bg
                }
                Rectangle {
                    visible: win.markDone
                    x: 0; y: 0; width: 2; height: parent.height
                    color: Theme.sage
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Rectangle {
                        implicitWidth: 16
                        implicitHeight: 16
                        color: win.markDone ? Theme.sage : "transparent"
                        border.width: 1
                        border.color: win.markDone ? Theme.sage : Theme.steel
                        Glyph {
                            visible: win.markDone
                            anchors.centerIn: parent
                            path: Icons.check
                            size: 11
                            color: Theme.bg
                        }
                    }
                    Txt {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: Pomodoro.activeTask ? ("Mark done: " + Pomodoro.activeTask.title) : ""
                        font.pixelSize: 12
                        color: win.markDone ? Theme.ivory : Theme.ash
                        elide: Text.ElideRight
                    }
                    Keycap { key: "CTRL+D"; label: "" }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { win.markDone = !win.markDone; input.forceActiveFocus(); }
                }
            }

            // ── Recent open thoughts (Offload mode) ───────
            ColumnLayout {
                visible: win.mode === "offload" && win.recentOffloads.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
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
                        onClicked: Pomodoro.commitClosure("", Pomodoro.pendingCloseAction, win.markDone)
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
