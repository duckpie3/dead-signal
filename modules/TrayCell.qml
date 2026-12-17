import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick
import qs.config
import qs.components

// System tray. Left click activates (or opens the menu for menu-only / configured apps),
// right click opens the Dead Signal menu popup, middle click triggers secondary action,
// scroll is forwarded to the app.
Cell {
    id: root

    required property var bar
    property var activeItem: null

    signal menuRequested(var item, Item anchorItem)

    // Items the bar already has a cell for (Config.trayHidden) are left out.
    function hidden(item) {
        const s = ((item.id || "") + " " + (item.title || "")).toLowerCase();
        return Config.trayHidden.some(n => s.indexOf(n) >= 0);
    }

    function preferMenu(item) {
        if (item.onlyMenu) return true;
        const s = ((item.id || "") + " " + (item.title || "")).toLowerCase();
        return Config.trayMenuOnClick.some(n => s.indexOf(n) >= 0);
    }

    visible: SystemTray.items.values.some(i => !root.hidden(i))
    hPad: 5
    spacing: 2

    Repeater {
        model: SystemTray.items

        Item {
            id: slot

            required property var modelData
            readonly property bool isOpen: root.activeItem === modelData

            visible: !root.hidden(modelData)
            implicitWidth: visible ? 22 : 0
            implicitHeight: 22

            Rectangle {
                anchors.fill: parent
                color: (mouse.containsMouse || slot.isOpen) ? Theme.steel : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.animMs } }
            }

            // Active copper pip along the top edge when this icon's menu is open.
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 0
                height: 2
                width: slot.isOpen ? parent.width : 0
                color: Theme.copper
                Behavior on width { NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
            }

            IconImage {
                anchors.centerIn: parent
                implicitSize: 14
                source: slot.modelData.icon
                opacity: (mouse.containsMouse || slot.isOpen) ? 1.0 : 0.8
                scale: mouse.pressed ? 0.9 : 1.0
                Behavior on opacity { NumberAnimation { duration: Theme.animMs } }
                Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuad } }
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor

                onClicked: m => {
                    if (m.button === Qt.LeftButton) {
                        if (slot.modelData.hasMenu && root.preferMenu(slot.modelData)) {
                            root.menuRequested(slot.modelData, slot);
                        } else {
                            slot.modelData.activate();
                        }
                    } else if (m.button === Qt.RightButton) {
                        if (slot.modelData.hasMenu) root.menuRequested(slot.modelData, slot);
                        else slot.modelData.activate();
                    } else {
                        slot.modelData.secondaryActivate();
                    }
                }

                onWheel: w => slot.modelData.scroll(w.angleDelta.y > 0 ? 1 : -1, false)
            }
        }
    }
}
