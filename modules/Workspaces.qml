import Quickshell
import Quickshell.Hyprland
import QtQuick
import qs.config
import qs.components

// Workspaces I–VI as flat cells. Active: a steel cell + copper top bar that travels to the new
// workspace in 6 px steps (0.16 s for a neighbour, up to 0.4 s), the numeral brightens on arrival.
// Occupied: teal pixel. Urgent: copper numeral + pixel. Empty: numeral only.
Item {
    id: root

    required property var screen

    implicitWidth: row.implicitWidth
    implicitHeight: Theme.cellHeight

    Chamfer {
        anchors.fill: parent
        cut: Theme.cut
        fillColor: Theme.panel
    }

    readonly property var mon: Hyprland.monitorFor(root.screen)
    readonly property var shown: mon ? mon.activeWorkspace : Hyprland.focusedWorkspace
    readonly property int activeIndex: shown && shown.id >= 1 && shown.id <= Config.workspaceCount ? shown.id - 1 : -1

    // The highlight glides smoothly with OutQuart easing and subtle kinetic stretch in transit.
    readonly property real stride: 31
    readonly property real goal: Math.max(0, activeIndex) * stride
    property real pos: 0
    property real trail: 0
    property bool ready: false
    readonly property bool moving: Math.abs(pos - goal) > 0.5

    onGoalChanged: {
        slide.stop();
        trailSlide.stop();
        if (!ready || Theme.reduceMotion) {
            pos = goal;
            trail = goal;
            ready = activeIndex >= 0;
            return;
        }
        const d = Math.max(1, Math.abs(goal - pos) / stride);
        const dur = Math.min(320, 175 + 32 * (d - 1));
        slide.from = pos;
        slide.to = goal;
        slide.duration = dur;
        slide.start();

        trailSlide.from = trail;
        trailSlide.to = goal;
        trailSlide.duration = Math.min(390, dur + 70);
        trailSlide.start();
    }
    Component.onCompleted: { pos = goal; trail = goal; ready = activeIndex >= 0; }
    onActiveIndexChanged: if (!ready && activeIndex >= 0) { pos = goal; trail = goal; ready = true; }

    NumberAnimation {
        id: slide
        target: root
        property: "pos"
        easing.type: Easing.OutQuart
    }

    NumberAnimation {
        id: trailSlide
        target: root
        property: "trail"
        easing.type: Easing.OutCubic
    }

    Item {
        visible: root.activeIndex >= 0
        readonly property real leadX: root.pos
        readonly property real lagX: root.pos >= root.trail
            ? Math.max(root.trail, root.pos - 16)
            : Math.min(root.trail, root.pos + 16)
        x: Math.min(leadX, lagX)
        width: 30 + Math.abs(leadX - lagX)
        height: parent.height

        Rectangle {
            anchors.fill: parent
            color: Theme.steel
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 2
            color: Theme.copper
        }
    }

    Row {
        id: row
        spacing: 1

        Repeater {
            model: Config.workspaceCount

            Item {
                id: cell

                required property int index
                readonly property int n: index + 1

                readonly property var ws: Hyprland.workspaces.values.find(w => w.id === cell.n)

                readonly property bool active: root.activeIndex === index
                readonly property bool lit: active && Math.abs(root.pos - root.goal) < 12
                readonly property bool urgent: !active && !!ws && ws.urgent === true
                readonly property bool occupied: !active && !urgent && !!ws

                width: 30
                height: Theme.cellHeight

                Rectangle {
                    anchors.fill: parent
                    color: !cell.active && mouse.containsMouse ? Theme.steel : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.animMs } }
                }

                // occupied / urgent pixel
                Rectangle {
                    x: parent.width - 5
                    y: 4
                    width: 2
                    height: 2
                    opacity: cell.urgent || cell.occupied ? 1 : 0
                    color: cell.urgent ? Theme.copper : Theme.teal
                    Behavior on opacity { NumberAnimation { duration: Theme.animMs } }
                    Behavior on color { ColorAnimation { duration: Theme.animMs } }
                }

                Mono {
                    anchors.centerIn: parent
                    text: Config.roman[cell.index]
                    font.weight: cell.lit ? Font.Medium : Font.Normal
                    color: cell.lit ? Theme.ivory
                         : cell.urgent ? Theme.copper
                         : mouse.containsMouse ? Theme.ivory
                         : Theme.dust
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Hyprland.dispatch(
                        Hyprland.usingLua
                            ? "hl.dsp.focus({ workspace = " + cell.n + " })"
                            : "workspace " + cell.n
                    )
                }
            }
        }
    }
}
