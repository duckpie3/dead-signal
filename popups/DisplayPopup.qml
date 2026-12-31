import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

Popup {
    id: root

    panelWidth: 340
    // Keep the Wayland popup surface at a steady height while the schedule drawer slides
    // open/closed so Hyprland never stretches or squashes the rest of the popup mid-animation.
    extraHeight: Math.max(0, Math.round(schedBody.implicitHeight - sched.Layout.preferredHeight))

    PopupHeader {
        title: "Display"
        tint: Theme.brass
        status: Brightness.device
    }

    // ── Brightness ─────────────────────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        Layout.bottomMargin: 14
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 2
            Lb { text: "Brightness"; Layout.fillWidth: true }
            Mono { text: Brightness.percent; font.pixelSize: 28; font.weight: Font.Medium }
            Mono {
                text: "%"
                font.pixelSize: 13
                color: Theme.dust
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: 3
            }
        }

        SegSlider {
            Layout.fillWidth: true
            from: 1
            to: 100
            step: 5
            value: Brightness.percent
            color: Theme.brass
            onMoved: v => Brightness.setPercent(v)
        }

        RowLayout {
            Layout.fillWidth: true
            Mono { text: "1"; font.pixelSize: 9; color: Theme.dust; Layout.fillWidth: true }
            Mono { text: "100"; font.pixelSize: 9; color: Theme.dust }
        }
    }

    Divider {}

    // ── Night light ────────────────────────────────────────
    Item {
        Layout.fillWidth: true
        implicitHeight: nightRow.implicitHeight + 24

        Rectangle {
            anchors.fill: parent
            color: nightHover.containsMouse ? Theme.steel : "transparent"
            opacity: 0.45
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        MouseArea {
            id: nightHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: NightLight.setOn(!NightLight.on)
        }

        RowLayout {
            id: nightRow
            anchors {
                left: parent.left; right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: 16; rightMargin: 16
            }
            spacing: 12

            Glyph {
                path: Icons.moon
                size: 16
                color: NightLight.error !== "" ? Theme.rust : (NightLight.on ? Theme.brass : Theme.dust)
                Behavior on color { ColorAnimation { duration: Theme.animMs } }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Txt { text: "Night light"; font.pixelSize: 13; Layout.fillWidth: true }
                Lb {
                    text: NightLight.error !== "" ? NightLight.error
                        : NightLight.on ? "On · warming the screen" : "Off"
                    color: NightLight.error !== "" ? Theme.rust : Theme.dust
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
            Toggle {
                checked: NightLight.on
                onColor: Theme.brass
                onToggled: NightLight.setOn(!NightLight.on)
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        Layout.bottomMargin: 8
        spacing: 4
        opacity: NightLight.on ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Theme.reduceMotion ? 0 : 150 } }

        RowLayout {
            Layout.fillWidth: true
            Lb { text: "Temperature"; Layout.fillWidth: true }
            Mono { text: NightLight.temp; font.pixelSize: 14 }
            Mono { text: " K"; font.pixelSize: 10; color: Theme.dust }
        }

        SegSlider {
            Layout.fillWidth: true
            enabled: NightLight.on
            from: 2500
            to: 6500
            step: 100
            value: NightLight.temp
            color: Theme.brass
            onMoved: v => NightLight.setTemp(v)
        }

        RowLayout {
            Layout.fillWidth: true
            Lb { text: "Warm"; Layout.fillWidth: true }
            Lb { text: "Neutral" }
        }
    }

    // ── Night light schedule (collapsible) ─────────────────
    // − time + stepper, 15 min per click (scroll on the time works too).
    component TimeStepper: RowLayout {
        id: ts
        property string label: ""
        property int minutes: 0
        signal stepped(int m)

        Layout.fillWidth: true
        spacing: 8

        Lb { text: ts.label; Layout.fillWidth: true }
        StepButton { path: Icons.minus; onClicked: ts.stepped(ts.minutes - 15) }
        Item {
            implicitWidth: 52
            implicitHeight: 24
            Mono {
                anchors.centerIn: parent
                text: NightLight.hhmm(ts.minutes)
                font.pixelSize: 15
                font.weight: Font.Medium
                color: Theme.ivory
            }
            MouseArea {
                anchors.fill: parent
                onWheel: w => ts.stepped(ts.minutes + (w.angleDelta.y > 0 ? 15 : -15))
            }
        }
        StepButton { path: Icons.plus; onClicked: ts.stepped(ts.minutes + 15) }
    }

    Item {
        Layout.fillWidth: true
        implicitHeight: 36

        Rectangle {
            anchors.fill: parent
            color: schedHeadMouse.containsMouse ? Theme.steel : "transparent"
            opacity: 0.45
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 10

            Glyph {
                path: Icons.clock
                size: 15
                color: NightLight.schedEnabled ? Theme.brass : Theme.dust
                Behavior on color { ColorAnimation { duration: Theme.animMs } }
            }
            Lb {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: NightLight.scheduleSummary
                color: NightLight.schedEnabled ? Theme.ash : Theme.dust
            }
            Glyph {
                path: Icons.chevRight
                size: 12
                color: schedHeadMouse.containsMouse ? Theme.ivory : Theme.dust
                rotation: NightLight.schedExpanded ? 90 : 0
                Behavior on rotation { NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
            }
        }

        MouseArea {
            id: schedHeadMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: NightLight.schedExpanded = !NightLight.schedExpanded
        }
    }

    Item {
        id: sched
        property real shown: NightLight.schedExpanded ? 1 : 0
        Behavior on shown { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }

        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(schedBody.implicitHeight * shown)
        implicitHeight: Layout.preferredHeight
        visible: shown > 0.001
        clip: true

        readonly property int nowMin: Time.date.getHours() * 60 + Time.date.getMinutes()

        ColumnLayout {
            id: schedBody
            x: 16
            width: root.panelWidth - 34
            spacing: 10
            opacity: sched.shown

            Item { implicitHeight: 2 }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Txt { text: "Automatic"; font.pixelSize: 12 }
                    Lb {
                        text: "Manual toggle holds until next change"
                        color: Theme.dust
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
                Toggle {
                    checked: NightLight.schedEnabled
                    onColor: Theme.brass
                    onToggled: NightLight.setSchedule({ enabled: !NightLight.schedEnabled })
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10
                opacity: NightLight.schedEnabled ? 1 : 0.4
                enabled: NightLight.schedEnabled
                Behavior on opacity { NumberAnimation { duration: Theme.animMs } }

                Row {
                    spacing: 6
                    ModeTab {
                        label: "Custom times"
                        accent: Theme.brass
                        active: NightLight.schedMode === "custom"
                        onClicked: NightLight.setSchedule({ mode: "custom" })
                    }
                    ModeTab {
                        label: "Sunset → sunrise"
                        accent: Theme.brass
                        active: NightLight.schedMode === "sun"
                        onClicked: NightLight.setSchedule({ mode: "sun" })
                    }
                }

                // Custom times
                TimeStepper {
                    visible: NightLight.schedMode === "custom"
                    label: "Turn on"
                    minutes: NightLight.schedStart
                    onStepped: m => NightLight.setSchedule({ start: m })
                }
                TimeStepper {
                    visible: NightLight.schedMode === "custom"
                    label: "Turn off"
                    minutes: NightLight.schedEnd
                    onStepped: m => NightLight.setSchedule({ end: m })
                }

                // Sun times (computed locally from the weather location)
                ColumnLayout {
                    visible: NightLight.schedMode === "sun"
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        Glyph { path: Icons.sunset; size: 13; color: Theme.copper }
                        Lb { text: "Sunset"; Layout.fillWidth: true }
                        Mono { text: NightLight.sun.polar === "" ? NightLight.hhmm(NightLight.sun.set) : "--:--"; font.pixelSize: 15; font.weight: Font.Medium }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Glyph { path: Icons.sun; size: 13; color: Theme.brass }
                        Lb { text: "Sunrise"; Layout.fillWidth: true }
                        Mono { text: NightLight.sun.polar === "" ? NightLight.hhmm(NightLight.sun.rise) : "--:--"; font.pixelSize: 15; font.weight: Font.Medium }
                    }
                    Lb {
                        text: Config.weatherPlace + " · set weatherLat / weatherLon in Config"
                        color: Theme.dust
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // 24 h timeline: brass hours are warmed, copper tick is now.
                Item {
                    id: timeline
                    Layout.fillWidth: true
                    implicitHeight: 22

                    readonly property int a: ((NightLight.activeStart % 1440) + 1440) % 1440
                    readonly property int b: ((NightLight.activeEnd % 1440) + 1440) % 1440
                    readonly property bool allNight: NightLight.schedMode === "sun" && NightLight.sun.polar === "night"
                    readonly property bool noNight: NightLight.schedMode === "sun" && NightLight.sun.polar === "day"

                    Row {
                        id: hours
                        y: 4
                        width: parent.width
                        spacing: 1
                        Repeater {
                            model: 24
                            Rectangle {
                                required property int index
                                width: (hours.width - 23) / 24
                                height: 8
                                readonly property bool lit: timeline.allNight
                                    || (!timeline.noNight && NightLight.inWindow(index * 60 + 30, timeline.a, timeline.b))
                                color: lit ? Theme.brass : Theme.steel
                                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                            }
                        }
                    }

                    Rectangle {
                        x: Math.round(sched.nowMin / 1440 * (parent.width - 2))
                        y: 0
                        width: 2
                        height: 16
                        color: Theme.copper
                    }

                    Mono { x: 0; y: 14; text: "00"; font.pixelSize: 8; color: Theme.dust }
                    Mono { x: (parent.width - width) / 2; y: 14; text: "12"; font.pixelSize: 8; color: Theme.dust }
                    Mono { x: parent.width - width; y: 14; text: "24"; font.pixelSize: 8; color: Theme.dust }
                }

                Lb {
                    Layout.fillWidth: true
                    color: Theme.dust
                    text: {
                        if (NightLight.schedMode === "sun" && NightLight.sun.polar !== "") return "";
                        return "Warm for " + NightLight.duration(NightLight.activeStart, NightLight.activeEnd)
                            + " · " + NightLight.temp + " K";
                    }
                    visible: text !== ""
                }
            }

            Item { implicitHeight: 6 }
        }
    }
}
