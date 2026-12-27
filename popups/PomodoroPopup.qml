import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

Popup {
    id: root

    panelWidth: 364
    // Keep the Wayland popup surface strictly constant across drawer open/close animations
    // so Hyprland never squashes the popup mid-transition.
    readonly property int maxDrawerH: 320
    surfaceHeight: topCol.implicitHeight + maxDrawerH + 2

    property string drawer: ""             // "" | "offload" | "settings"
    function toggleDrawer(name) { drawer = (drawer === name) ? "" : name; }

    onOpenChanged: if (!open) drawer = ""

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

    readonly property color tomatoColor: Pomodoro.ended ? Theme.copper
        : (Pomodoro.driftActive && Pomodoro.lockedIn) ? Theme.copper
        : Pomodoro.phase === "focus"
            ? (Pomodoro.running ? (Pomodoro.isIgnition ? Theme.sage : Theme.rust) : Theme.ash)
        : Pomodoro.phase === "short" ? (Pomodoro.running ? Theme.sage : Theme.ash)
        : (Pomodoro.running ? Theme.brass : Theme.ash)

    readonly property int pctDisplay: Pomodoro.isFlow
        ? Math.max(0, Math.min(100, Math.round(Pomodoro.progress * 100)))
        : Math.max(0, Math.min(100, Math.round((1 - Pomodoro.progress) * 100)))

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

    // Upper portion wrapped in its own ColumnLayout so drawers animate independently below it.
    ColumnLayout {
        id: topCol
        Layout.fillWidth: true
        spacing: 0

        PopupHeader {
            title: "Deep Focus"
            tint: root.tomatoColor
            status: Pomodoro.mode === "pomodoro"
                ? ("Round " + Pomodoro.round + " / " + Pomodoro.rounds)
                : (Pomodoro.modeLabel(Pomodoro.mode) + " · " + Pomodoro.daysReturned + "d ret")
            statusColor: Theme.ash
        }

        // ── Mode Tabs (Ignition / Pomodoro / Flow) ────────
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: Pomodoro.mode === "pomodoro" ? 6 : 12
            spacing: 1

            Repeater {
                model: root.modes

                Item {
                    id: mtab
                    required property var modelData
                    readonly property bool on: Pomodoro.mode === modelData.id

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 28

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
                        spacing: 6
                        Lb {
                            text: mtab.modelData.label
                            color: mtab.on || mtMouse.containsMouse ? Theme.ivory : Theme.dust
                            Behavior on color { ColorAnimation { duration: Theme.animMs } }
                        }
                        Lb { text: mtab.modelData.sub; color: Theme.dust }
                    }
                    MouseArea {
                        id: mtMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Pomodoro.setMode(mtab.modelData.id)
                    }
                }
            }
        }

        // ── Classic Pomodoro Phase Sub-Tabs ───────────────
        RowLayout {
            visible: Pomodoro.mode === "pomodoro"
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 12
            spacing: 1

            Repeater {
                model: root.phases
                Item {
                    id: ptab
                    required property var modelData
                    readonly property bool on: Pomodoro.phase === modelData.id
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 22

                    Rectangle {
                        anchors.fill: parent
                        color: ptab.on ? Theme.steel : (ptMouse.containsMouse ? Theme.panel : Theme.bg)
                        opacity: ptab.on ? 0.85 : 0.7
                    }
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        Lb {
                            text: ptab.modelData.label
                            color: ptab.on || ptMouse.containsMouse ? Theme.ivory : Theme.dust
                        }
                        Lb { text: Pomodoro.cfg[ptab.modelData.id]; color: Theme.dust }
                    }
                    MouseArea {
                        id: ptMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Pomodoro.pick(ptab.modelData.id)
                    }
                }
            }
        }

        // ── Context Banner: Ignition Promote / Active Goal / Ready-to-Resume / Break ─
        Item {
            visible: Pomodoro.ignitionDone || (Pomodoro.active && Pomodoro.phase === "focus")
                || (!Pomodoro.active && Pomodoro.resumeNote !== "")
                || (Pomodoro.active && Pomodoro.phase !== "focus")
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 12
            implicitHeight: bannerCol.implicitHeight + 16

            Chamfer { anchors.fill: parent; cut: 5; fillColor: Theme.bg }
            Rectangle {
                x: 0; y: 0; width: 2; height: parent.height
                color: Pomodoro.ignitionDone ? Theme.sage
                     : (Pomodoro.driftActive && Pomodoro.lockedIn) ? Theme.copper
                     : Pomodoro.active && Pomodoro.phase !== "focus" ? Theme.brass
                     : Pomodoro.active ? Theme.teal
                     : Theme.brass
            }

            ColumnLayout {
                id: bannerCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 6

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
                        spacing: 6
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
                    visible: Pomodoro.active && Pomodoro.phase === "focus" && !Pomodoro.ignitionDone
                    Layout.fillWidth: true
                    spacing: 5
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Txt {
                            Layout.fillWidth: true
                            text: Pomodoro.currentGoal !== "" ? Pomodoro.currentGoal : "Focused block active"
                            font.pixelSize: 12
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
                        spacing: 8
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

                // 3) Idle + saved Ready-to-Resume step
                RowLayout {
                    visible: !Pomodoro.active && Pomodoro.resumeNote !== ""
                    Layout.fillWidth: true
                    spacing: 8
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Lb { text: "READY TO RESUME"; color: Theme.brass }
                        Txt {
                            Layout.fillWidth: true
                            text: Pomodoro.resumeNote
                            font.pixelSize: 12
                            color: Theme.ivory
                            elide: Text.ElideRight
                        }
                    }
                    ActionButton {
                        label: "Ignite"
                        primary: true
                        accent: Theme.sage
                        onClicked: {
                            Pomodoro.startSession(Pomodoro.resumeNote, "ignition");
                            root.dismissed();
                        }
                    }
                }

                // 4) Restorative break cue + digest flush
                RowLayout {
                    visible: Pomodoro.active && Pomodoro.phase !== "focus"
                    Layout.fillWidth: true
                    spacing: 8
                    Txt {
                        Layout.fillWidth: true
                        text: "Step away from screens · stretch · clear digest"
                        font.pixelSize: 11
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

        // ── Specimen Vessel Hero: pixel tomato + DotClock/stats ─
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 12
            spacing: 14

            Item {
                implicitWidth: 128
                implicitHeight: 118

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
                    anchors.verticalCenterOffset: -3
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
                    anchors.bottomMargin: 4
                    text: Pomodoro.ended ? "00%" : String(root.pctDisplay).padStart(2, "0") + "%"
                    font.pixelSize: 9
                    color: Pomodoro.ended ? Theme.copper : Theme.dust
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 118
                spacing: 0

                DotClock {
                    Layout.alignment: Qt.AlignHCenter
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
                    Layout.topMargin: 7
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 4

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

        // ── Rounds (Pomodoro) + Next phase hint ───────────
        RowLayout {
            visible: Pomodoro.mode === "pomodoro"
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 12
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

        // ── Pending Asymmetric Loosen Strip ───────────────
        ColumnLayout {
            visible: Pomodoro.pendingLoosens.length > 0
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 10
            spacing: 4

            Repeater {
                model: Pomodoro.pendingLoosens

                Item {
                    id: pl
                    required property var modelData
                    readonly property int leftSec: (Pomodoro.tickNo, Math.max(0, Math.ceil((modelData.applyAt - Date.now()) / 1000)))
                    Layout.fillWidth: true
                    implicitHeight: 28

                    Chamfer { anchors.fill: parent; cut: 4; fillColor: Theme.bg }
                    Rectangle { x: 0; y: 0; width: 2; height: parent.height; color: Theme.copper }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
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

        // ── Transport controls ────────────────────────────
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: 14
            spacing: 10

            ChamferButton {
                path: Icons.note
                color: Pomodoro.openOffloadCount > 0 ? Theme.teal : Theme.ash
                badge: Pomodoro.openOffloadCount > 0 ? String(Pomodoro.openOffloadCount) : ""
                onClicked: { root.dismissed(); Pomodoro.openOffload(); }
            }
            ChamferButton {
                visible: Pomodoro.active
                path: Icons.reboot
                color: Theme.ash
                onClicked: Pomodoro.reset()
            }
            ChamferButton {
                big: true
                path: Pomodoro.running ? Icons.pause : Icons.play
                bar: Pomodoro.running ? root.tomatoColor : Theme.copper
                onClicked: {
                    if (!Pomodoro.active) {
                        root.dismissed();
                        Pomodoro.openStartPrompt(Pomodoro.mode);
                    } else {
                        Pomodoro.toggle();
                    }
                }
            }
            ChamferButton {
                path: (Pomodoro.active && Pomodoro.phase === "focus") ? Icons.check : Icons.next
                color: (Pomodoro.active && Pomodoro.phase === "focus") ? Theme.sage : Theme.ivory
                onClicked: {
                    if (Pomodoro.active && Pomodoro.phase === "focus") {
                        root.dismissed();
                        Pomodoro.requestClosure("break");
                    } else {
                        Pomodoro.skip();
                    }
                }
            }
        }

        // ── Accordion Drawer 1: Offload Scratchpad Header ─
        Divider {}

        Item {
            Layout.fillWidth: true
            implicitHeight: 36

            Rectangle {
                anchors.fill: parent
                color: offHeadMouse.containsMouse ? Theme.steel : "transparent"
                opacity: 0.45
                Behavior on color { ColorAnimation { duration: Theme.animMs } }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 10

                Glyph {
                    path: Icons.note
                    size: 14
                    color: root.drawer === "offload" ? Theme.teal : Theme.dust
                }
                Lb {
                    Layout.fillWidth: true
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

        // ── Accordion Drawer 2: Calibration & Guards Header ─
        Divider {}

        Item {
            Layout.fillWidth: true
            implicitHeight: 36

            Rectangle {
                anchors.fill: parent
                color: cfgHeadMouse.containsMouse ? Theme.steel : "transparent"
                opacity: 0.45
                Behavior on color { ColorAnimation { duration: Theme.animMs } }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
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

    // ── Drawer 1 Body: Thought Offload Scratchpad ─────────
    Item {
        id: offloadDrawer
        property real shown: root.drawer === "offload" ? 1 : 0
        Behavior on shown { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }

        readonly property int targetH: Math.min(root.maxDrawerH, Math.max(96, offloadBody.implicitHeight + 8))
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(targetH * shown)
        implicitHeight: Layout.preferredHeight
        visible: shown > 0.001
        clip: true

        Flickable {
            anchors.fill: parent
            contentWidth: width
            contentHeight: offloadBody.implicitHeight + 8
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            opacity: offloadDrawer.shown

            ColumnLayout {
                id: offloadBody
                x: 16
                width: root.panelWidth - 34
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    spacing: 6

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
                    Layout.topMargin: 12
                    Layout.bottomMargin: 12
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
                        implicitHeight: 30

                        Rectangle {
                            anchors.fill: parent
                            color: ohov.hovered ? Theme.steel : Theme.bg
                            opacity: oitem.modelData.done ? 0.55 : 0.85
                        }
                        HoverHandler { id: ohov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 6
                            spacing: 8

                            Glyph {
                                path: Icons.check
                                size: 12
                                color: oitem.modelData.done ? Theme.sage : Theme.dust
                            }
                            Txt {
                                Layout.fillWidth: true
                                text: oitem.modelData.text
                                font.pixelSize: 12
                                font.strikeout: oitem.modelData.done
                                color: oitem.modelData.done ? Theme.dust : Theme.ivory
                                elide: Text.ElideRight
                            }
                            IconButton {
                                visible: ohov.hovered
                                path: Icons.close
                                onClicked: Pomodoro.removeOffload(oitem.modelData.id)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: 28
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Pomodoro.toggleOffload(oitem.modelData.id)
                        }
                    }
                }

                Item { implicitHeight: 6 }
            }
        }
    }

    // ── Drawer 2 Body: Calibration & Autonomy-First Guards ─
    Item {
        id: cfgDrawer
        property real shown: root.drawer === "settings" ? 1 : 0
        Behavior on shown { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }

        readonly property int targetH: Math.min(root.maxDrawerH, cfgBody.implicitHeight + 6)
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(targetH * shown)
        implicitHeight: Layout.preferredHeight
        visible: shown > 0.001
        clip: true

        Flickable {
            anchors.fill: parent
            contentWidth: width
            contentHeight: cfgBody.implicitHeight + 6
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            opacity: cfgDrawer.shown

            ColumnLayout {
                id: cfgBody
                x: 16
                width: root.panelWidth - 34
                spacing: 0

                Repeater {
                    model: root.steppers

                    RowLayout {
                        id: srow
                        required property var modelData
                        readonly property int value: Pomodoro.cfg[modelData.key]

                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        spacing: 10

                        Txt { text: srow.modelData.label; font.pixelSize: 12; Layout.fillWidth: true }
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

                Divider { Layout.topMargin: 6; Layout.bottomMargin: 8 }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 10
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Txt { text: "Auto-start next Pomodoro phase"; font.pixelSize: 12 }
                        Lb { text: Pomodoro.auto ? "Phases roll automatically" : "Waits for you after each phase" }
                    }
                    Toggle { checked: Pomodoro.auto; onToggled: Pomodoro.setAuto(!Pomodoro.auto) }
                }

                Divider { Layout.bottomMargin: 8 }

                Lb {
                    text: "CALIBRATED GUARDS · TIGHTEN INSTANT · LOOSEN DELAYED"
                    color: Theme.brass
                    Layout.bottomMargin: 8
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 8
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Txt { text: "Exit-first friction overlay"; font.pixelSize: 12 }
                        Lb { text: "Intercepts drift with [Enter] Return to Work" }
                    }
                    Toggle {
                        checked: Pomodoro.cfg.frictionEnabled
                        onToggled: Pomodoro.requestGuardSetting("frictionEnabled", !Pomodoro.cfg.frictionEnabled, "Disable friction overlay")
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 8
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Txt { text: "Contextual grayscale on drift"; font.pixelSize: 12 }
                        Lb { text: "Desaturates only while off-task (preserves hyprsunset)" }
                    }
                    Toggle {
                        checked: Pomodoro.cfg.grayscaleOnDrift
                        onToggled: Pomodoro.requestGuardSetting("grayscaleOnDrift", !Pomodoro.cfg.grayscaleOnDrift, "Disable drift grayscale")
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 6
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Txt { text: "Rotate 3-intervention pool"; font.pixelSize: 12 }
                        Lb { text: "Prevents habituation with transparent opt-outs" }
                    }
                    Toggle {
                        checked: Pomodoro.cfg.rotationEnabled
                        onToggled: Pomodoro.requestGuardSetting("rotationEnabled", !Pomodoro.cfg.rotationEnabled, "Disable rotation")
                    }
                }

                // Transparent per-intervention opt-out chips (HabitLab Study 3).
                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 10
                    spacing: 4

                    Repeater {
                        model: Pomodoro.interventionNames
                        Item {
                            id: ichip
                            required property string modelData
                            required property int index
                            readonly property bool on: !!(Pomodoro.cfg.pool && Pomodoro.cfg.pool[index])

                            Layout.fillWidth: true
                            implicitHeight: 24

                            Rectangle {
                                anchors.fill: parent
                                color: ichip.on ? Theme.steel : Theme.bg
                                border.width: 1
                                border.color: ichip.on ? Theme.teal : Theme.steel
                            }
                            Lb {
                                anchors.centerIn: parent
                                text: ichip.modelData
                                color: ichip.on ? Theme.ivory : Theme.dust
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Pomodoro.requestGuardSetting("pool:" + ichip.index, !ichip.on, "Disable " + ichip.modelData + " mode")
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 14
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Txt { text: "Scheduled notification digests"; font.pixelSize: 12 }
                        Lb { text: (Notifs.digestTimes || []).join(" · ") + " + breaks" }
                    }
                    Toggle {
                        checked: Notifs.digestEnabled
                        onToggled: Pomodoro.requestGuardSetting("digestEnabled", !Notifs.digestEnabled, "Disable scheduled digests")
                    }
                }
            }
        }
    }
}
