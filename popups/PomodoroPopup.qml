import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

Popup {
    id: root

    panelWidth: 340
    // Keep the Wayland popup surface at a strictly constant height (never dependent on the
    // animated drawer's current height) so Hyprland never squashes the popup mid-collapse.
    surfaceHeight: topCol.implicitHeight + cfgBody.implicitHeight + 2

    property bool showSettings: false

    readonly property var phases: [
        { id: "focus", label: "Focus" },
        { id: "short", label: "Short" },
        { id: "long", label: "Long" }
    ]
    readonly property var steppers: [
        { key: "focus", label: "Focus", unit: "min", min: 5, max: 90, step: 5 },
        { key: "short", label: "Short break", unit: "min", min: 1, max: 30, step: 1 },
        { key: "long", label: "Long break", unit: "min", min: 5, max: 60, step: 5 },
        { key: "rounds", label: "Rounds before long break", unit: "", min: 2, max: 8, step: 1 }
    ]

    readonly property color tomatoColor: Pomodoro.ended ? Theme.copper
        : Pomodoro.phase === "focus" ? (Pomodoro.running ? Theme.rust : Theme.ash)
        : Pomodoro.phase === "short" ? (Pomodoro.running ? Theme.sage : Theme.ash)
        : (Pomodoro.running ? Theme.brass : Theme.ash)

    readonly property int pctLeft: Math.max(0, Math.min(100, Math.round((1 - Pomodoro.progress) * 100)))

    // Mini 5x4 pixel tomato pip for the round tracker.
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

        // Stem pixel
        Rectangle { x: 6; y: 0; width: 2; height: 2; color: pip.stem }
        // Body rows (5x3 rounded shape)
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

    // Static upper portion wrapped in its own ColumnLayout so its height is strictly constant
    // and never shifts or re-polishes while the Durations drawer animates.
    ColumnLayout {
        id: topCol
        Layout.fillWidth: true
        spacing: 0

    PopupHeader {
        title: "Focus timer"
        tint: root.tomatoColor
        status: "Round " + Pomodoro.round + " / " + Pomodoro.rounds
        statusColor: Theme.ash
    }

    // ── Phase tabs ────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        Layout.bottomMargin: 14
        spacing: 1

        Repeater {
            model: root.phases

            Item {
                id: tab
                required property var modelData
                readonly property bool on: Pomodoro.phase === modelData.id

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 28

                Rectangle {
                    anchors.fill: parent
                    color: tab.on ? Theme.steel : (tabMouse.containsMouse ? Theme.panel : Theme.bg)
                    Behavior on color { ColorAnimation { duration: Theme.animMs } }
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: tab.on ? parent.width : 0
                    height: 2
                    color: tab.modelData.id === "focus" ? Theme.rust
                        : tab.modelData.id === "short" ? Theme.sage
                        : Theme.brass
                    Behavior on width { NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 7
                    Lb {
                        text: tab.modelData.label
                        color: tab.on || tabMouse.containsMouse ? Theme.ivory : Theme.dust
                        Behavior on color { ColorAnimation { duration: Theme.animMs } }
                    }
                    Lb { text: Pomodoro.cfg[tab.modelData.id]; color: Theme.dust }
                }
                MouseArea {
                    id: tabMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Pomodoro.pick(tab.modelData.id)
                }
            }
        }
    }

    // ── Specimen Vessel Hero: pixel tomato + DotClock/stats ─
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        Layout.bottomMargin: 14
        spacing: 14

        // Reticle bay framing the draining pixel tomato.
        Item {
            implicitWidth: 128
            implicitHeight: 118

            Chamfer { anchors.fill: parent; cut: 7; fillColor: Theme.bg }

            // Subtle corner registration ticks (bottom-right copper).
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
                progress: Pomodoro.progress
                running: Pomodoro.running
                ended: Pomodoro.ended
                bodyColor: root.tomatoColor
                stemColor: Pomodoro.running ? Theme.sage : Theme.dust
                shellColor: Theme.steel
                emptyColor: Theme.panel
                pixel: 5
                gap: 2
            }

            // Tiny percentage readout in bottom-left corner of the bay.
            Mono {
                x: 8
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                text: Pomodoro.ended ? "00%" : String(root.pctLeft).padStart(2, "0") + "%"
                font.pixelSize: 9
                color: Pomodoro.ended ? Theme.copper : Theme.dust
            }
        }

        // Right column: DotClock readout + state telemetry.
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
                Layout.topMargin: 8
                columns: 2
                columnSpacing: 10
                rowSpacing: 5

                Lb { text: "State"; Layout.fillWidth: true }
                Mono {
                    text: Pomodoro.stateText
                    color: Pomodoro.ended ? Theme.copper : Pomodoro.ink
                    font.pixelSize: 11
                    Layout.alignment: Qt.AlignRight
                }
                Lb { text: "Ends"; Layout.fillWidth: true }
                Mono {
                    text: Pomodoro.endsAt
                    font.pixelSize: 11
                    Layout.alignment: Qt.AlignRight
                }
                Lb { text: "Today"; Layout.fillWidth: true }
                Mono {
                    text: String(Pomodoro.doneToday).padStart(2, "0")
                    font.pixelSize: 11
                    Layout.alignment: Qt.AlignRight
                }
            }
        }
    }

    // ── Rounds (mini pixel tomatoes) + Next phase ─────────
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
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

    // ── Transport controls ────────────────────────────────
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        Layout.bottomMargin: 14
        spacing: 12

        ChamferButton { path: Icons.reboot; color: Theme.ash; onClicked: Pomodoro.reset() }
        ChamferButton {
            big: true
            path: Pomodoro.running ? Icons.pause : Icons.play
            bar: Pomodoro.running ? root.tomatoColor : Theme.copper
            onClicked: Pomodoro.toggle()
        }
        ChamferButton { path: Icons.next; onClicked: Pomodoro.skip() }
    }

    // ── Collapsible Durations & Auto-start drawer ─────────
    Divider {}

    Item {
        Layout.fillWidth: true
        implicitHeight: 38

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
                color: root.showSettings ? Theme.ivory : Theme.dust
                Behavior on color { ColorAnimation { duration: Theme.animMs } }
            }
            Lb {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: Pomodoro.cfg.focus + " · " + Pomodoro.cfg.short + " · " + Pomodoro.cfg.long + " min  ×" + Pomodoro.cfg.rounds
                color: root.showSettings ? Theme.ash : Theme.dust
            }
            Glyph {
                path: Icons.chevRight
                size: 12
                color: cfgHeadMouse.containsMouse ? Theme.ivory : Theme.dust
                rotation: root.showSettings ? 90 : 0
                Behavior on rotation { NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
            }
        }

        MouseArea {
            id: cfgHeadMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.showSettings = !root.showSettings
        }
    }
    }

    Item {
        id: cfgDrawer
        property real shown: root.showSettings ? 1 : 0
        Behavior on shown { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }

        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(cfgBody.implicitHeight * shown)
        implicitHeight: Layout.preferredHeight
        visible: shown > 0.001
        clip: true

        ColumnLayout {
            id: cfgBody
            x: 16
            width: root.panelWidth - 34
            spacing: 0
            opacity: cfgDrawer.shown

            Repeater {
                model: root.steppers

                RowLayout {
                    id: srow
                    required property var modelData
                    readonly property int value: Pomodoro.cfg[modelData.key]

                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    spacing: 10

                    Txt { text: srow.modelData.label; font.pixelSize: 13; Layout.fillWidth: true }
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

            Divider { Layout.topMargin: 6 }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 10
                Layout.bottomMargin: 14
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Txt { text: "Start next phase automatically"; font.pixelSize: 13 }
                    Lb { text: Pomodoro.auto ? "Phases flow on without asking" : "Waits for you after each phase" }
                }
                Toggle { checked: Pomodoro.auto; onToggled: Pomodoro.setAuto(!Pomodoro.auto) }
            }
        }
    }
}
