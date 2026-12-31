import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

Popup {
    id: root

    panelWidth: 420
    // Keep the Wayland popup surface strictly constant across drawer open/close animations
    // so Hyprland never squashes the popup mid-transition.
    readonly property int maxDrawerH: 360
    surfaceHeight: topCol.implicitHeight + maxDrawerH + 2

    property string drawer: ""             // "" | "backlog" | "offload" | "settings"
    function toggleDrawer(name) { drawer = (drawer === name) ? "" : name; }

    onOpenChanged: {
        if (open) {
            if (!Pomodoro.active) focusInputTimer.restart();
        } else {
            focusInputTimer.stop();
            drawer = "";
            quickTaskInput.text = "";
        }
    }

    onBackingWindowVisibleChanged: {
        if (backingWindowVisible && root.open && !Pomodoro.active) {
            Qt.callLater(() => root.focusField(quickTaskInput));
        }
    }

    Timer {
        id: focusInputTimer
        interval: 60
        onTriggered: if (root.open && !Pomodoro.active) root.focusField(quickTaskInput)
    }

    readonly property var modes: [
        { id: "ignition", label: "Ignition", sub: Pomodoro.cfg.ignition + "m" },
        { id: "pomodoro", label: "Pomodoro", sub: Pomodoro.cfg.focus + "m" },
        { id: "flow",     label: "Flow",     sub: "∞" }
    ]
    readonly property var phases: [
        { id: "focus", label: "Focus" },
        { id: "short", label: "Short" },
        { id: "long",  label: "Long" }
    ]
    readonly property var steppers: [
        { key: "ignition",       label: "Ignition micro-start",     unit: "min", min: 2,  max: 5,   step: 1  },
        { key: "focus",          label: "Pomodoro focus",           unit: "min", min: 5,  max: 90,  step: 5  },
        { key: "short",          label: "Short break",              unit: "min", min: 1,  max: 30,  step: 1  },
        { key: "long",           label: "Long break",               unit: "min", min: 5,  max: 60,  step: 5  },
        { key: "rounds",         label: "Rounds before long break", unit: "",    min: 2,  max: 8,   step: 1  },
        { key: "flowCueMin",     label: "Flow effort cue (0 = off)",unit: "min", min: 0,  max: 120, step: 15 },
        { key: "loosenDelayMin", label: "Asymmetric loosen delay",  unit: "min", min: 0,  max: 60,  step: 5  }
    ]

    readonly property color modeAccent: Pomodoro.mode === "ignition" ? Theme.sage
        : Pomodoro.mode === "flow" ? Theme.teal
        : Theme.rust

    readonly property color tomatoColor: Pomodoro.ended ? Theme.copper
        : (Pomodoro.driftActive && Pomodoro.lockedIn) ? Theme.copper
        : Pomodoro.phase === "focus"
            ? (Pomodoro.running ? (Pomodoro.isIgnition ? Theme.sage : Theme.rust) : Theme.ash)
        : Pomodoro.phase === "short" ? (Pomodoro.running ? Theme.sage : Theme.ash)
        : (Pomodoro.running ? Theme.brass : Theme.ash)

    readonly property int pctDisplay: Pomodoro.isFlow
        ? Math.max(0, Math.min(100, Math.round(Pomodoro.progress * 100)))
        : Math.max(0, Math.min(100, Math.round((1 - Pomodoro.progress) * 100)))

    function submitQuickTask() {
        const txt = quickTaskInput.text.trim();
        if (!txt) return;
        Pomodoro.addTask(txt, "today");
        quickTaskInput.text = "";
    }

    // Mini 5x4 pixel tomato pip for the Pomodoro round tracker.
    component TomatoPip: Item {
        id: pip
        property bool done: false
        property bool current: false

        implicitWidth: 14
        implicitHeight: 11

        readonly property color fill: done ? Theme.rust
            : current ? (Pomodoro.phase === "focus" ? Theme.brass : Pomodoro.tint)
            : Theme.steel
        readonly property color stem: (done || current) ? Theme.sage : Theme.steel

        Rectangle { x: 6; y: 0; width: 2; height: 2; color: pip.stem }
        Rectangle { x: 3; y: 3; width: 2; height: 2; color: pip.fill }
        Rectangle { x: 6; y: 3; width: 2; height: 2; color: pip.fill }
        Rectangle { x: 9; y: 3; width: 2; height: 2; color: pip.fill }
        Rectangle { x: 0; y: 6; width: 2; height: 2; color: pip.fill; opacity: pip.done || pip.current ? 1 : 0.65 }
        Rectangle { x: 3; y: 6; width: 2; height: 2; color: pip.fill; opacity: pip.done ? 1 : 0.35 }
        Rectangle { x: 6; y: 6; width: 2; height: 2; color: pip.fill; opacity: pip.done ? 1 : 0.35 }
        Rectangle { x: 9; y: 6; width: 2; height: 2; color: pip.fill; opacity: pip.done ? 1 : 0.35 }
        Rectangle { x: 12; y: 6; width: 2; height: 2; color: pip.fill; opacity: pip.done || pip.current ? 1 : 0.65 }
        Rectangle { x: 3; y: 9; width: 2; height: 2; color: pip.fill }
        Rectangle { x: 6; y: 9; width: 2; height: 2; color: pip.fill }
        Rectangle { x: 9; y: 9; width: 2; height: 2; color: pip.fill }
    }

    // Compact chamfered launch button (▶) embedded on task rows.
    component MiniPlayBtn: Item {
        id: mpb
        property color accent: root.modeAccent
        signal clicked()

        implicitWidth: 28
        implicitHeight: 28
        scale: mpbMouse.pressed ? 0.92 : 1.0
        Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuad } }

        Chamfer {
            anchors.fill: parent
            cut: 4
            fillColor: mpbMouse.containsMouse ? mpb.accent : Theme.steel
            Behavior on fillColor { ColorAnimation { duration: Theme.animMs } }
        }
        Chamfer {
            anchors.fill: parent
            anchors.margins: 1
            cut: 3
            fillColor: mpbMouse.containsMouse ? Theme.steel : Theme.panel
            Behavior on fillColor { ColorAnimation { duration: Theme.animMs } }
        }
        Rectangle { x: 4; y: 1; width: parent.width - 8; height: 2; color: mpb.accent }
        Glyph {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 1
            path: Icons.play
            size: 11
            color: mpbMouse.containsMouse ? Theme.ivory : mpb.accent
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }
        MouseArea {
            id: mpbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mpb.clicked()
        }
    }

    // Upper portion wrapped in its own ColumnLayout so drawers animate independently below it.
    ColumnLayout {
        id: topCol
        Layout.fillWidth: true
        spacing: 0

        PopupHeader {
            title: "Deep Focus"
            tint: Pomodoro.active ? root.tomatoColor : (Pomodoro.openTodayCount > 0 ? Theme.copper : Theme.brass)
            status: !Pomodoro.active
                ? (String(Pomodoro.openTodayCount).padStart(2, "0") + "/03 TODAY · " + Pomodoro.daysReturned + "D RET")
                : (Pomodoro.mode === "pomodoro"
                    ? ("Round " + Pomodoro.round + " / " + Pomodoro.rounds)
                    : (Pomodoro.modeLabel(Pomodoro.mode) + " · " + Pomodoro.daysReturned + "d ret"))
            statusColor: Theme.ash
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.topMargin: 14
            Layout.bottomMargin: 12
        }

        // ── Mode Tabs (Ignition / Pomodoro / Flow) ────────
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.bottomMargin: (Pomodoro.mode === "pomodoro" && Pomodoro.active) ? 8 : 16
            spacing: 6

            Repeater {
                model: root.modes

                ModeTab {
                    required property var modelData

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 34
                    cut: 5
                    label: modelData.label
                    sub: modelData.sub
                    active: Pomodoro.mode === modelData.id
                    accent: modelData.id === "ignition" ? Theme.sage
                          : modelData.id === "flow" ? Theme.teal
                          : Theme.rust
                    onClicked: Pomodoro.setMode(modelData.id)
                }
            }
        }

        // ══════════════════════════════════════════════════
        // IDLE VIEW: Task-First Launch Hub (Today 0..3)
        // ══════════════════════════════════════════════════
        ColumnLayout {
            visible: !Pomodoro.active
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.bottomMargin: 16
            spacing: 10

            // Section header + Tie-break CTA.
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Lb { text: "TODAY QUEUE"; color: Theme.brass }
                Mono {
                    text: String(Pomodoro.openTodayCount).padStart(2, "0") + "/03"
                    font.pixelSize: 10
                    color: Theme.dust
                }
                Item { Layout.fillWidth: true }
                ActionButton {
                    visible: Pomodoro.openTodayCount >= 2
                    label: "Tie-break"
                    accent: root.modeAccent
                    onClicked: {
                        root.dismissed();
                        Pomodoro.tieBreakStart(Pomodoro.mode);
                    }
                }
            }

            // Quick-add input (adds to Today while < 3, otherwise Backlog).
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item {
                    id: quickTaskBox
                    Layout.fillWidth: true
                    implicitHeight: 36

                    Chamfer {
                        anchors.fill: parent
                        cut: 4
                        fillColor: quickTaskInput.activeFocus ? root.modeAccent : Theme.steel
                        Behavior on fillColor { ColorAnimation { duration: Theme.animMs } }
                    }
                    Chamfer {
                        anchors.fill: parent
                        anchors.margins: 1
                        cut: 3
                        fillColor: Theme.bg
                    }

                    HoverHandler { cursorShape: Qt.IBeamCursor }
                    TapHandler {
                        onPressedChanged: if (pressed) root.focusField(quickTaskInput)
                    }

                    TextInput {
                        id: quickTaskInput
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        activeFocusOnPress: true
                        activeFocusOnTab: true
                        selectByMouse: true
                        color: Theme.ivory
                        selectionColor: Theme.steel
                        selectedTextColor: Theme.ivory
                        font.family: Theme.sans
                        font.pixelSize: 13
                        clip: true

                        cursorDelegate: Rectangle {
                            width: 2
                            color: root.modeAccent
                            visible: quickTaskInput.activeFocus
                            SequentialAnimation on opacity {
                                running: quickTaskInput.activeFocus && !Theme.reduceMotion
                                loops: Animation.Infinite
                                NumberAnimation { from: 1.0; to: 0.25; duration: 520; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.25; to: 1.0; duration: 520; easing.type: Easing.InOutSine }
                            }
                        }

                        Text {
                            visible: quickTaskInput.text === ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: Pomodoro.openTodayCount < 3
                                ? "Add a concrete task for Today…"
                                : "Today full (3/3) — adds to Backlog…"
                            color: Theme.dust
                            font: quickTaskInput.font
                        }

                        Keys.onReturnPressed: event => {
                            root.submitQuickTask();
                            event.accepted = true;
                        }
                        Keys.onEnterPressed: event => {
                            root.submitQuickTask();
                            event.accepted = true;
                        }
                        Keys.onEscapePressed: event => {
                            if (quickTaskInput.text !== "") {
                                quickTaskInput.text = "";
                                event.accepted = true;
                            }
                        }
                    }
                }

                StepButton {
                    path: Icons.plus
                    enabled: quickTaskInput.text.trim() !== ""
                    onClicked: root.submitQuickTask()
                }
            }

            // Today task cards (strictly capped at 3 slots).
            ColumnLayout {
                visible: Pomodoro.openTodayCount > 0
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: Pomodoro.todayTasks

                    Item {
                        id: trow
                        required property var modelData
                        required property int index
                        readonly property bool flagship: index === 0
                        readonly property bool hasResume: !!(modelData.resumeStep && modelData.resumeStep !== "")

                        Layout.fillWidth: true
                        implicitHeight: hasResume ? 54 : 42

                        Chamfer {
                            anchors.fill: parent
                            cut: 5
                            fillColor: thov.hovered ? Theme.steel : Theme.bg
                            Behavior on fillColor { ColorAnimation { duration: Theme.animMs } }
                        }
                        Rectangle {
                            x: 0; y: 0; width: 2; height: parent.height
                            color: trow.flagship ? root.modeAccent : Theme.steel
                        }

                        HoverHandler { id: thov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 8

                            // Slot number + click-to-complete check button.
                            Item {
                                implicitWidth: 24
                                implicitHeight: 24

                                Rectangle {
                                    anchors.fill: parent
                                    color: chkMouse.containsMouse ? Theme.panel : "transparent"
                                    border.width: 1
                                    border.color: chkMouse.containsMouse ? Theme.sage : Theme.steel
                                }
                                Mono {
                                    visible: !chkMouse.containsMouse
                                    anchors.centerIn: parent
                                    text: "0" + (trow.index + 1)
                                    font.pixelSize: 10
                                    color: trow.flagship ? root.modeAccent : Theme.dust
                                }
                                Glyph {
                                    visible: chkMouse.containsMouse
                                    anchors.centerIn: parent
                                    path: Icons.check
                                    size: 12
                                    color: Theme.sage
                                }
                                MouseArea {
                                    id: chkMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Pomodoro.toggleTaskDone(trow.modelData.id)
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 2

                                Txt {
                                    Layout.fillWidth: true
                                    text: trow.modelData.title
                                    font.pixelSize: 13
                                    font.weight: trow.flagship ? Font.Medium : Font.Normal
                                    color: Theme.ivory
                                    elide: Text.ElideRight
                                }
                                Lb {
                                    visible: trow.hasResume
                                    Layout.fillWidth: true
                                    text: "NEXT · " + trow.modelData.resumeStep
                                    color: Theme.brass
                                    elide: Text.ElideRight
                                }
                            }

                            // Hover-only quiet management actions.
                            IconButton {
                                visible: thov.hovered && !trow.flagship
                                path: Icons.arrowUp
                                onClicked: Pomodoro.promoteTaskTop(trow.modelData.id)
                            }
                            IconButton {
                                visible: thov.hovered
                                path: Icons.arrowDown
                                onClicked: Pomodoro.moveTaskBucket(trow.modelData.id, "backlog")
                            }
                            IconButton {
                                visible: thov.hovered
                                path: Icons.close
                                onClicked: Pomodoro.removeTask(trow.modelData.id)
                            }

                            // Direct ▶ launch in the currently selected mode.
                            MiniPlayBtn {
                                onClicked: {
                                    root.dismissed();
                                    Pomodoro.startTask(trow.modelData.id, Pomodoro.mode);
                                }
                            }
                        }
                    }
                }
            }

            // Calm empty state when Today has 0 tasks.
            Item {
                visible: Pomodoro.openTodayCount === 0
                Layout.fillWidth: true
                implicitHeight: emptyCol.implicitHeight + 24

                Chamfer { anchors.fill: parent; cut: 5; fillColor: Theme.bg }

                ColumnLayout {
                    id: emptyCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 8

                    Txt {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: "Add 1–3 concrete tasks above, then hit ▶ to start " + Pomodoro.modeLabel(Pomodoro.mode) + "."
                        font.pixelSize: 12
                        color: Theme.ash
                        wrapMode: Text.Wrap
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8

                        ActionButton {
                            visible: Pomodoro.openBacklogCount > 0
                            label: "Pull from Backlog"
                            primary: true
                            accent: Theme.brass
                            onClicked: Pomodoro.moveTaskBucket(Pomodoro.backlogTasks[0].id, "today")
                        }
                        ActionButton {
                            visible: Pomodoro.resumeNote !== ""
                            label: "Resume last step"
                            accent: root.modeAccent
                            onClicked: {
                                root.dismissed();
                                Pomodoro.startSession(Pomodoro.resumeNote, Pomodoro.mode, "");
                            }
                        }
                        ActionButton {
                            visible: Pomodoro.openBacklogCount === 0 && Pomodoro.resumeNote === ""
                            label: "Quick " + Pomodoro.modeLabel(Pomodoro.mode)
                            primary: true
                            accent: root.modeAccent
                            onClicked: {
                                root.dismissed();
                                Pomodoro.openStartPrompt(Pomodoro.mode);
                            }
                        }
                    }
                }
            }

            // Quiet telemetry & quick-action footer strip.
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 10

                Mono {
                    text: "TODAY " + String(Pomodoro.doneToday).padStart(2, "0") + " · " + Pomodoro.focusMinToday + "M"
                    font.pixelSize: 10
                    color: Theme.dust
                }
                Mono {
                    text: "COMEBACKS " + Pomodoro.comebacksToday
                    font.pixelSize: 10
                    color: Pomodoro.comebacksToday > 0 ? Theme.sage : Theme.dust
                }
                Item { Layout.fillWidth: true }
                ActionButton {
                    label: "Offload"
                    accent: Theme.teal
                    onClicked: { root.dismissed(); Pomodoro.openOffload(); }
                }
            }
        }

        // ══════════════════════════════════════════════════
        // ACTIVE VIEW: Classic Phase Tabs + Goal Banner + Specimen Vessel Hero
        // ══════════════════════════════════════════════════
        RowLayout {
            visible: Pomodoro.active && Pomodoro.mode === "pomodoro"
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.bottomMargin: 14
            spacing: 6

            Repeater {
                model: root.phases
                ModeTab {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 28
                    cut: 4
                    label: modelData.label
                    sub: String(Pomodoro.cfg[modelData.id])
                    active: Pomodoro.phase === modelData.id
                    accent: modelData.id === "focus" ? Theme.rust
                          : modelData.id === "short" ? Theme.sage
                          : Theme.brass
                    onClicked: Pomodoro.pick(modelData.id)
                }
            }
        }

        // Active Goal / Ignition Promotion / Restorative Break Banner.
        Item {
            visible: Pomodoro.active
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.bottomMargin: 16
            implicitHeight: bannerCol.implicitHeight + 22

            Chamfer { anchors.fill: parent; cut: 5; fillColor: Theme.bg }
            Rectangle {
                x: 0; y: 0; width: 2; height: parent.height
                color: Pomodoro.ignitionDone ? Theme.sage
                     : (Pomodoro.driftActive && Pomodoro.lockedIn) ? Theme.copper
                     : Pomodoro.phase !== "focus" ? Theme.brass
                     : Theme.teal
            }

            ColumnLayout {
                id: bannerCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 8

                // 1) Ignition complete -> promote or stop cleanly
                ColumnLayout {
                    visible: Pomodoro.ignitionDone
                    Layout.fillWidth: true
                    spacing: 8
                    Txt {
                        Layout.fillWidth: true
                        text: "Micro-start complete. Keep rolling or stop cleanly."
                        font.pixelSize: 12
                        color: Theme.ivory
                        wrapMode: Text.Wrap
                    }
                    RowLayout {
                        spacing: 8
                        ActionButton {
                            label: "→ Flowtime"
                            primary: true
                            accent: Theme.teal
                            onClicked: Pomodoro.promoteFromIgnition("flow")
                        }
                        ActionButton {
                            label: "→ " + Pomodoro.cfg.focus + "m"
                            accent: Theme.rust
                            onClicked: Pomodoro.promoteFromIgnition("pomodoro")
                        }
                        ActionButton {
                            label: "Done"
                            onClicked: { root.dismissed(); Pomodoro.requestClosure("stop"); }
                        }
                    }
                }

                // 2) Active focus goal + ACTrain focus score
                ColumnLayout {
                    visible: Pomodoro.phase === "focus" && !Pomodoro.ignitionDone
                    Layout.fillWidth: true
                    spacing: 7
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Txt {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: Pomodoro.currentGoal !== "" ? Pomodoro.currentGoal : "Focused block active"
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Theme.ivory
                            elide: Text.ElideRight
                        }
                        Mono {
                            text: String(Math.round(Pomodoro.focusScore))
                            font.pixelSize: 11
                            color: Pomodoro.driftActive ? Theme.copper : Theme.teal
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        SegMeter {
                            count: 10
                            filled: Math.max(0, Math.min(10, Math.round(Pomodoro.focusScore / 10)))
                            segW: 4
                            segH: 7
                            onColor: Pomodoro.driftActive ? Theme.copper : Theme.teal
                        }
                        Item { Layout.fillWidth: true }
                        Lb {
                            text: Pomodoro.driftActive ? "DRIFTING"
                                : Pomodoro.overrideActive ? ("PASS · " + Pomodoro.fmt(Pomodoro.overrideLeftSec))
                                : Pomodoro.isIdle ? "IDLE"
                                : "ON-TASK"
                            color: Pomodoro.driftActive ? Theme.copper
                                 : Pomodoro.overrideActive ? Theme.brass
                                 : Theme.sage
                        }
                    }
                }

                // 3) Restorative break cue + digest flush
                RowLayout {
                    visible: Pomodoro.phase !== "focus"
                    Layout.fillWidth: true
                    spacing: 10
                    Txt {
                        Layout.fillWidth: true
                        text: "Step away from screens · stretch · clear digest"
                        font.pixelSize: 12
                        color: Theme.ash
                        wrapMode: Text.Wrap
                    }
                    ActionButton {
                        visible: Notifs.heldForDigest > 0
                        label: "Flush " + Notifs.heldForDigest
                        accent: Theme.brass
                        onClicked: Notifs.flushDigest("break")
                    }
                }
            }
        }

        // Specimen Vessel Hero (active sessions).
        RowLayout {
            visible: Pomodoro.active
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.bottomMargin: 16
            spacing: 18

            Item {
                implicitWidth: 132
                implicitHeight: 130

                Chamfer { anchors.fill: parent; cut: 7; fillColor: Theme.bg }

                Rectangle { x: 0; y: 0; width: 7; height: 1; color: Theme.steel }
                Rectangle { x: 0; y: 0; width: 1; height: 7; color: Theme.steel }
                Rectangle { anchors.right: parent.right; y: 0; width: 7; height: 1; color: Theme.steel }
                Rectangle { anchors.right: parent.right; y: 0; width: 1; height: 7; color: Theme.steel }
                Rectangle { x: 0; anchors.bottom: parent.bottom; width: 7; height: 1; color: Theme.steel }
                Rectangle { x: 0; anchors.bottom: parent.bottom; width: 1; height: 7; color: Theme.steel }
                Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 7; height: 1; color: Theme.copper }
                Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 1; height: 7; color: Theme.copper }

                PixelTomato {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -4
                    progress: Pomodoro.isFlow ? (1 - Pomodoro.progress) : Pomodoro.progress
                    running: Pomodoro.running
                    ended: Pomodoro.ended
                    bodyColor: root.tomatoColor
                    stemColor: Pomodoro.running ? Theme.sage : Theme.dust
                    shellColor: Theme.steel
                    emptyColor: Theme.panel
                    pixel: 5
                    gap: 2
                }

                Mono {
                    x: 8
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 5
                    text: Pomodoro.ended ? "00%" : String(root.pctDisplay).padStart(2, "0") + "%"
                    font.pixelSize: 9
                    color: Pomodoro.ended ? Theme.copper : Theme.dust
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 130
                spacing: 0

                DotClock {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 2
                    text: Pomodoro.fmt(Pomodoro.secsLeft)
                    pixel: 6
                    gap: 3
                    pulseColon: Pomodoro.running
                    lit: Pomodoro.ended ? Theme.copper : Pomodoro.ink
                }

                Item { Layout.fillHeight: true }

                Divider {}

                GridLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    columns: 2
                    columnSpacing: 12
                    rowSpacing: 6

                    Lb { text: "State"; Layout.fillWidth: true }
                    Mono {
                        text: Pomodoro.stateText
                        color: Pomodoro.ended ? Theme.copper : Pomodoro.ink
                        font.pixelSize: 11
                        Layout.alignment: Qt.AlignRight
                    }
                    Lb { text: Pomodoro.isFlow ? "Break" : "Ends"; Layout.fillWidth: true }
                    Mono {
                        text: Pomodoro.endsAt
                        font.pixelSize: 11
                        Layout.alignment: Qt.AlignRight
                    }
                    Lb { text: "Today"; Layout.fillWidth: true }
                    Mono {
                        text: String(Pomodoro.doneToday).padStart(2, "0") + " · " + Pomodoro.focusMinToday + "m"
                        font.pixelSize: 11
                        Layout.alignment: Qt.AlignRight
                    }
                    Lb { text: "Comebacks"; Layout.fillWidth: true }
                    Mono {
                        text: String(Pomodoro.comebacksToday) + " · " + Pomodoro.daysReturned + "d"
                        color: Pomodoro.comebacksToday > 0 ? Theme.sage : Theme.ivory
                        font.pixelSize: 11
                        Layout.alignment: Qt.AlignRight
                    }
                }
            }
        }

        // Rounds (active Pomodoro).
        RowLayout {
            visible: Pomodoro.active && Pomodoro.mode === "pomodoro"
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.bottomMargin: 14
            spacing: 10

            Row {
                spacing: 5
                Repeater {
                    model: Pomodoro.rounds
                    TomatoPip {
                        required property int index
                        readonly property int n: index + 1
                        done: n < Pomodoro.round
                        current: n === Pomodoro.round
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Lb {
                text: "Next: " + Pomodoro.phaseName(Pomodoro.nextPhase) + " " + Pomodoro.fmt(Pomodoro.dur(Pomodoro.nextPhase))
                color: Theme.dust
            }
        }

        // Active transport controls.
        RowLayout {
            visible: Pomodoro.active
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 2
            Layout.bottomMargin: 18
            spacing: 14

            ChamferButton {
                path: Icons.note
                color: Pomodoro.openOffloadCount > 0 ? Theme.teal : Theme.ash
                badge: Pomodoro.openOffloadCount > 0 ? String(Pomodoro.openOffloadCount) : ""
                onClicked: { root.dismissed(); Pomodoro.openOffload(); }
            }
            ChamferButton {
                path: Icons.reboot
                color: Theme.ash
                onClicked: Pomodoro.reset()
            }
            ChamferButton {
                big: true
                path: Pomodoro.running ? Icons.pause : Icons.play
                bar: Pomodoro.running ? root.tomatoColor : Theme.copper
                onClicked: Pomodoro.toggle()
            }
            ChamferButton {
                path: Pomodoro.phase === "focus" ? Icons.check : Icons.next
                color: Pomodoro.phase === "focus" ? Theme.sage : Theme.ivory
                onClicked: {
                    if (Pomodoro.phase === "focus") {
                        root.dismissed();
                        Pomodoro.requestClosure("break");
                    } else {
                        Pomodoro.skip();
                    }
                }
            }
        }

        // ── Pending Asymmetric Loosen Strip (both idle & active) ─
        ColumnLayout {
            visible: Pomodoro.pendingLoosens.length > 0
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            Layout.bottomMargin: 12
            spacing: 6

            Repeater {
                model: Pomodoro.pendingLoosens

                Item {
                    id: pl
                    required property var modelData
                    readonly property int leftSec: (Pomodoro.tickNo, Math.max(0, Math.ceil((modelData.applyAt - Date.now()) / 1000)))
                    Layout.fillWidth: true
                    implicitHeight: 30

                    Chamfer { anchors.fill: parent; cut: 4; fillColor: Theme.bg }
                    Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.copper }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 8

                        Lb {
                            Layout.fillWidth: true
                            text: pl.modelData.label + " · " + Pomodoro.fmt(pl.leftSec)
                            color: Theme.copper
                            elide: Text.ElideRight
                        }
                        ActionButton {
                            label: "Cancel"
                            accent: Theme.ivory
                            onClicked: Pomodoro.cancelPendingLoosen(pl.modelData.key)
                        }
                    }
                }
            }
        }

        // ── Accordion Drawer 1: Backlog / Tasks Header ────
        Divider {}

        Item {
            Layout.fillWidth: true
            implicitHeight: 40

            Rectangle {
                anchors.fill: parent
                color: bkHeadMouse.containsMouse ? Theme.steel : "transparent"
                opacity: 0.45
                Behavior on color { ColorAnimation { duration: Theme.animMs } }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: 10

                Glyph {
                    path: Icons.inbox
                    size: 14
                    color: root.drawer === "backlog" ? Theme.brass : Theme.dust
                }
                Lb {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: Pomodoro.active
                        ? ("Tasks · " + Pomodoro.openTodayCount + " today · " + Pomodoro.openBacklogCount + " backlog")
                        : ("Backlog · " + Pomodoro.openBacklogCount + " parked" + (Pomodoro.doneTasks.length > 0 ? (" · " + Pomodoro.doneTasks.length + " done") : ""))
                    color: root.drawer === "backlog" ? Theme.ivory : Theme.dust
                }
                Glyph {
                    path: Icons.chevRight
                    size: 12
                    color: bkHeadMouse.containsMouse ? Theme.ivory : Theme.dust
                    rotation: root.drawer === "backlog" ? 90 : 0
                    Behavior on rotation { NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
                }
            }

            MouseArea {
                id: bkHeadMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleDrawer("backlog")
            }
        }

        // ── Accordion Drawer 2: Offload Scratchpad Header ─
        Divider {}

        Item {
            Layout.fillWidth: true
            implicitHeight: 40

            Rectangle {
                anchors.fill: parent
                color: offHeadMouse.containsMouse ? Theme.steel : "transparent"
                opacity: 0.45
                Behavior on color { ColorAnimation { duration: Theme.animMs } }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: 10

                Glyph {
                    path: Icons.note
                    size: 14
                    color: root.drawer === "offload" ? Theme.teal : Theme.dust
                }
                Lb {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: "Thought offload · " + Pomodoro.openOffloadCount + " open"
                    color: root.drawer === "offload" ? Theme.ivory : Theme.dust
                }
                Glyph {
                    path: Icons.chevRight
                    size: 12
                    color: offHeadMouse.containsMouse ? Theme.ivory : Theme.dust
                    rotation: root.drawer === "offload" ? 90 : 0
                    Behavior on rotation { NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
                }
            }

            MouseArea {
                id: offHeadMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleDrawer("offload")
            }
        }

        // ── Accordion Drawer 3: Calibration & Guards Header ─
        Divider {}

        Item {
            Layout.fillWidth: true
            implicitHeight: 40

            Rectangle {
                anchors.fill: parent
                color: cfgHeadMouse.containsMouse ? Theme.steel : "transparent"
                opacity: 0.45
                Behavior on color { ColorAnimation { duration: Theme.animMs } }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: 10

                Glyph {
                    path: Icons.sliders
                    size: 14
                    color: root.drawer === "settings" ? Theme.ivory : Theme.dust
                }
                Lb {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: "Calibration & guards · " + (Pomodoro.cfg.frictionEnabled ? "Guard ON" : "Guard OFF")
                    color: root.drawer === "settings" ? Theme.ash : Theme.dust
                }
                Glyph {
                    path: Icons.chevRight
                    size: 12
                    color: cfgHeadMouse.containsMouse ? Theme.ivory : Theme.dust
                    rotation: root.drawer === "settings" ? 90 : 0
                    Behavior on rotation { NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
                }
            }

            MouseArea {
                id: cfgHeadMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleDrawer("settings")
            }
        }
    }

    // ── Drawer 1 Body: Backlog (and Today when Active) + Done ─
    Item {
        id: backlogDrawer
        property real shown: root.drawer === "backlog" ? 1 : 0
        Behavior on shown { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }

        readonly property int targetH: Math.min(root.maxDrawerH, Math.max(108, backlogBody.implicitHeight + 16))
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(targetH * shown)
        implicitHeight: Layout.preferredHeight
        visible: shown > 0.001
        clip: true

        Flickable {
            id: backlogFlick
            anchors.fill: parent
            contentWidth: width
            contentHeight: backlogBody.implicitHeight + 16
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            opacity: backlogDrawer.shown

            ColumnLayout {
                id: backlogBody
                x: 18
                y: 8
                width: backlogFlick.width - 36
                spacing: 8

                // When active, show Today queue inside this drawer too.
                Lb {
                    visible: Pomodoro.active && Pomodoro.openTodayCount > 0
                    text: "TODAY (" + Pomodoro.openTodayCount + "/3)"
                    color: Theme.brass
                }

                Repeater {
                    model: Pomodoro.active ? Pomodoro.todayTasks : []

                    Item {
                        id: atrow
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 34

                        Rectangle {
                            anchors.fill: parent
                            color: athov.hovered ? Theme.steel : Theme.bg
                            border.width: Pomodoro.activeTaskId === atrow.modelData.id ? 1 : 0
                            border.color: Theme.teal
                        }
                        HoverHandler { id: athov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 8

                            Glyph {
                                path: Icons.check
                                size: 12
                                color: Pomodoro.activeTaskId === atrow.modelData.id ? Theme.teal : Theme.dust
                            }
                            Txt {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: atrow.modelData.title
                                font.pixelSize: 12
                                color: Theme.ivory
                                elide: Text.ElideRight
                            }
                            ActionButton {
                                visible: athov.hovered && Pomodoro.activeTaskId !== atrow.modelData.id
                                label: "Switch"
                                accent: root.modeAccent
                                onClicked: {
                                    root.dismissed();
                                    Pomodoro.startTask(atrow.modelData.id, Pomodoro.mode);
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: 64
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Pomodoro.toggleTaskDone(atrow.modelData.id)
                        }
                    }
                }

                // Backlog / Parking Lot items.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Lb { text: "PARKING LOT · BACKLOG"; color: Theme.dust; Layout.fillWidth: true }
                    ActionButton {
                        visible: Pomodoro.doneTasks.length > 0
                        label: "Clear done"
                        onClicked: Pomodoro.clearDoneTasks()
                    }
                }

                Lb {
                    visible: Pomodoro.openBacklogCount === 0 && Pomodoro.doneTasks.length === 0
                    Layout.topMargin: 10
                    Layout.bottomMargin: 10
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: "Backlog is clear."
                }

                Repeater {
                    model: Pomodoro.backlogTasks.slice(0, 14)

                    Item {
                        id: brow
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 36

                        Rectangle {
                            anchors.fill: parent
                            color: bhov.hovered ? Theme.steel : Theme.bg
                        }
                        HoverHandler { id: bhov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 6

                            Txt {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: brow.modelData.title
                                font.pixelSize: 12
                                color: Theme.ash
                                elide: Text.ElideRight
                            }
                            ActionButton {
                                visible: bhov.hovered
                                label: "↑ Today"
                                accent: Theme.brass
                                onClicked: Pomodoro.moveTaskBucket(brow.modelData.id, "today")
                            }
                            IconButton {
                                visible: bhov.hovered
                                path: Icons.play
                                onClicked: {
                                    root.dismissed();
                                    Pomodoro.startTask(brow.modelData.id, Pomodoro.mode);
                                }
                            }
                            IconButton {
                                visible: bhov.hovered
                                path: Icons.close
                                onClicked: Pomodoro.removeTask(brow.modelData.id)
                            }
                        }
                    }
                }

                // Completed tasks (quietly collapsible history).
                Lb {
                    visible: Pomodoro.doneTasks.length > 0
                    Layout.topMargin: 4
                    text: "COMPLETED (" + Pomodoro.doneTasks.length + ")"
                    color: Theme.sage
                }

                Repeater {
                    model: Pomodoro.doneTasks.slice(0, 6)

                    Item {
                        id: drow
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 30

                        Rectangle { anchors.fill: parent; color: Theme.bg; opacity: 0.55 }
                        HoverHandler { id: dhov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 8

                            Glyph { path: Icons.check; size: 12; color: Theme.sage }
                            Txt {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: drow.modelData.title
                                font.pixelSize: 12
                                font.strikeout: true
                                color: Theme.dust
                                elide: Text.ElideRight
                            }
                            IconButton {
                                visible: dhov.hovered
                                path: Icons.close
                                onClicked: Pomodoro.removeTask(drow.modelData.id)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: 28
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Pomodoro.toggleTaskDone(drow.modelData.id)
                        }
                    }
                }
            }
        }
    }

    // ── Drawer 2 Body: Thought Offload Scratchpad ─────────
    Item {
        id: offloadDrawer
        property real shown: root.drawer === "offload" ? 1 : 0
        Behavior on shown { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }

        readonly property int targetH: Math.min(root.maxDrawerH, Math.max(112, offloadBody.implicitHeight + 16))
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(targetH * shown)
        implicitHeight: Layout.preferredHeight
        visible: shown > 0.001
        clip: true

        Flickable {
            id: offloadFlick
            anchors.fill: parent
            contentWidth: width
            contentHeight: offloadBody.implicitHeight + 16
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            opacity: offloadDrawer.shown

            ColumnLayout {
                id: offloadBody
                x: 18
                y: 8
                width: offloadFlick.width - 36
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    ActionButton {
                        label: "+ Capture"
                        primary: true
                        accent: Theme.teal
                        onClicked: { root.dismissed(); Pomodoro.openOffload(); }
                    }
                    Item { Layout.fillWidth: true }
                    ActionButton {
                        visible: Pomodoro.offloads.some(o => o.done)
                        label: "Clear done"
                        onClicked: Pomodoro.clearDoneOffloads()
                    }
                }

                Lb {
                    visible: Pomodoro.offloads.length === 0
                    Layout.topMargin: 14
                    Layout.bottomMargin: 14
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: "No thoughts parked yet."
                }

                Repeater {
                    model: Pomodoro.offloads.slice(0, 12)

                    Item {
                        id: oitem
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 34

                        Rectangle {
                            anchors.fill: parent
                            color: ohov.hovered ? Theme.steel : Theme.bg
                            opacity: oitem.modelData.done ? 0.55 : 0.85
                        }
                        HoverHandler { id: ohov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 6

                            Glyph {
                                path: Icons.check
                                size: 12
                                color: oitem.modelData.done ? Theme.sage : Theme.dust
                            }
                            Txt {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: oitem.modelData.text
                                font.pixelSize: 12
                                font.strikeout: oitem.modelData.done
                                color: oitem.modelData.done ? Theme.dust : Theme.ivory
                                elide: Text.ElideRight
                            }
                            ActionButton {
                                visible: ohov.hovered && !oitem.modelData.done
                                label: "→ Task"
                                accent: Theme.brass
                                onClicked: Pomodoro.promoteOffloadToTask(oitem.modelData.id)
                            }
                            IconButton {
                                visible: ohov.hovered
                                path: Icons.close
                                onClicked: Pomodoro.removeOffload(oitem.modelData.id)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: 84
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Pomodoro.toggleOffload(oitem.modelData.id)
                        }
                    }
                }
            }
        }
    }

    // ── Drawer 3 Body: Calibration & Autonomy-First Guards ─
    Item {
        id: cfgDrawer
        property real shown: root.drawer === "settings" ? 1 : 0
        Behavior on shown { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }

        readonly property int targetH: Math.min(root.maxDrawerH, cfgBody.implicitHeight + 16)
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(targetH * shown)
        implicitHeight: Layout.preferredHeight
        visible: shown > 0.001
        clip: true

        Flickable {
            id: cfgFlick
            anchors.fill: parent
            contentWidth: width
            contentHeight: cfgBody.implicitHeight + 16
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            opacity: cfgDrawer.shown

            ColumnLayout {
                id: cfgBody
                x: 18
                y: 8
                width: cfgFlick.width - 36
                spacing: 0

                Repeater {
                    model: root.steppers

                    RowLayout {
                        id: srow
                        required property var modelData
                        readonly property int value: Pomodoro.cfg[modelData.key]

                        Layout.fillWidth: true
                        Layout.preferredHeight: 36
                        spacing: 10

                        Txt {
                            text: srow.modelData.label
                            font.pixelSize: 13
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                        }
                        StepButton {
                            path: Icons.minus
                            enabled: srow.value > srow.modelData.min
                            onClicked: Pomodoro.setDur(srow.modelData.key, Math.max(srow.modelData.min, srow.value - srow.modelData.step))
                        }
                        Row {
                            Layout.preferredWidth: 56
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 4
                            leftPadding: Math.max(0, (56 - (valueText.implicitWidth + unitText.implicitWidth + 4)) / 2)
                            Mono { id: valueText; text: srow.value; font.pixelSize: 12 }
                            Mono { id: unitText; text: srow.modelData.unit; font.pixelSize: 10; color: Theme.dust }
                        }
                        StepButton {
                            path: Icons.plus
                            enabled: srow.value < srow.modelData.max
                            onClicked: Pomodoro.setDur(srow.modelData.key, Math.min(srow.modelData.max, srow.value + srow.modelData.step))
                        }
                    }
                }

                Divider { Layout.topMargin: 8; Layout.bottomMargin: 12 }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 12
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 3
                        Txt { Layout.fillWidth: true; elide: Text.ElideRight; text: "Auto-start next Pomodoro phase"; font.pixelSize: 13 }
                        Lb { Layout.fillWidth: true; elide: Text.ElideRight; text: Pomodoro.auto ? "Phases roll automatically" : "Waits for you after each phase" }
                    }
                    Toggle { checked: Pomodoro.auto; onToggled: Pomodoro.setAuto(!Pomodoro.auto) }
                }

                Divider { Layout.bottomMargin: 12 }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 10
                    spacing: 8
                    Lb { text: "CALIBRATED GUARDS"; color: Theme.brass }
                    Lb {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                        text: "TIGHTEN NOW · LOOSEN DELAYED"
                        color: Theme.dust
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 12
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 3
                        Txt { Layout.fillWidth: true; elide: Text.ElideRight; text: "Exit-first friction overlay"; font.pixelSize: 13 }
                        Lb { Layout.fillWidth: true; elide: Text.ElideRight; text: "Defaults to [Enter] Return to Work" }
                    }
                    Toggle {
                        checked: Pomodoro.cfg.frictionEnabled
                        onToggled: Pomodoro.requestGuardSetting("frictionEnabled", !Pomodoro.cfg.frictionEnabled, "Disable friction overlay")
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 12
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 3
                        Txt { Layout.fillWidth: true; elide: Text.ElideRight; text: "Contextual grayscale on drift"; font.pixelSize: 13 }
                        Lb { Layout.fillWidth: true; elide: Text.ElideRight; text: "Desaturates on drift · keeps hyprsunset" }
                    }
                    Toggle {
                        checked: Pomodoro.cfg.grayscaleOnDrift
                        onToggled: Pomodoro.requestGuardSetting("grayscaleOnDrift", !Pomodoro.cfg.grayscaleOnDrift, "Disable drift grayscale")
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 8
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 3
                        Txt { Layout.fillWidth: true; elide: Text.ElideRight; text: "Rotate 3-intervention pool"; font.pixelSize: 13 }
                        Lb { Layout.fillWidth: true; elide: Text.ElideRight; text: "Prevents habituation with opt-outs" }
                    }
                    Toggle {
                        checked: Pomodoro.cfg.rotationEnabled
                        onToggled: Pomodoro.requestGuardSetting("rotationEnabled", !Pomodoro.cfg.rotationEnabled, "Disable rotation")
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 14
                    spacing: 6

                    Repeater {
                        model: Pomodoro.interventionNames
                        ModeTab {
                            required property string modelData
                            required property int index
                            readonly property bool on: !!(Pomodoro.cfg.pool && Pomodoro.cfg.pool[index])

                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: 28
                            cut: 4
                            label: modelData
                            active: on
                            accent: Theme.teal
                            onClicked: Pomodoro.requestGuardSetting("pool:" + index, !on, "Disable " + modelData + " mode")
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 12
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 3
                        Txt { Layout.fillWidth: true; elide: Text.ElideRight; text: "Scheduled notification digests"; font.pixelSize: 13 }
                        Lb { Layout.fillWidth: true; elide: Text.ElideRight; text: (Notifs.digestTimes || []).join(" · ") + " + breaks" }
                    }
                    Toggle {
                        checked: Notifs.digestEnabled
                        onToggled: Pomodoro.requestGuardSetting("digestEnabled", !Notifs.digestEnabled, "Disable scheduled digests")
                    }
                }
            }
        }

        // Subtle scroll indicator on the right edge when content overflows the drawer viewport.
        Rectangle {
            visible: cfgFlick.contentHeight > cfgFlick.height + 2
            anchors.right: parent.right
            anchors.rightMargin: 4
            y: Math.round(6 + (cfgFlick.height - 12 - height)
                * Math.max(0, Math.min(1, cfgFlick.contentY / Math.max(1, cfgFlick.contentHeight - cfgFlick.height))))
            width: 2
            height: Math.max(24, Math.round((cfgFlick.height - 12) * (cfgFlick.height / Math.max(1, cfgFlick.contentHeight))))
            color: Theme.steel
            opacity: cfgDrawer.shown
        }
    }
}
