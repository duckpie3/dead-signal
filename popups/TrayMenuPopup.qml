import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components

// Custom Dead Signal popup menu for SystemTray items, backed by QsMenuOpener.
// Replaces SystemTrayItem.display() which relies on Qt's platform menu plugin and
// silently fails on Hyprland/Wayland layer-shell bars.
Popup {
    id: root

    property var trayItem: null
    property var stack: []

    panelWidth: 248

    readonly property var currentMenu: stack.length > 0
        ? stack[stack.length - 1].handle
        : (trayItem ? trayItem.menu : null)

    readonly property string headerTitle: stack.length > 0
        ? stack[stack.length - 1].title
        : (trayItem ? (trayItem.title || trayItem.tooltipTitle || trayItem.id || "Tray") : "Tray")

    function cleanLabel(s) {
        return (s || "").replace(/&&/g, "\u0000").replace(/&/g, "").replace(/\u0000/g, "&").trim();
    }

    function pushSubmenu(entry) {
        const next = root.stack.slice();
        next.push({ title: root.cleanLabel(entry.text) || "Submenu", handle: entry });
        root.stack = next;
    }

    function popSubmenu() {
        if (root.stack.length === 0) return;
        root.stack = root.stack.slice(0, root.stack.length - 1);
    }

    onOpenChanged: if (!open) root.stack = []
    onTrayItemChanged: root.stack = []

    QsMenuOpener {
        id: opener
        menu: root.open ? root.currentMenu : null
    }

    PopupHeader {
        title: root.headerTitle
        tint: Theme.ash
        status: root.stack.length > 0 ? "Submenu" : ""
    }

    // Back row when inside a nested submenu.
    Item {
        visible: root.stack.length > 0
        Layout.fillWidth: true
        implicitHeight: 28

        Rectangle {
            anchors.fill: parent
            color: backMouse.containsMouse ? Theme.steel : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 8

            Glyph { path: Icons.chevLeft; size: 12; color: Theme.copper }
            Lb { text: "Back"; color: backMouse.containsMouse ? Theme.ivory : Theme.ash; Layout.fillWidth: true }
        }

        MouseArea {
            id: backMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.popSubmenu()
        }
    }

    Divider { visible: root.stack.length > 0 }

    Flickable {
        id: scroller
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(440, Math.max(32, entriesCol.implicitHeight))
        Layout.bottomMargin: 6
        contentWidth: width
        contentHeight: entriesCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: entriesCol
            width: scroller.width
            spacing: 0

            Repeater {
                model: opener.children

                Item {
                    id: row
                    required property var modelData
                    readonly property bool sep: modelData.isSeparator
                    readonly property bool ok: modelData.enabled
                    readonly property bool sub: modelData.hasChildren
                    readonly property string label: root.cleanLabel(modelData.text)

                    Layout.fillWidth: true
                    implicitHeight: sep ? 9 : 30

                    // Separator
                    Rectangle {
                        visible: row.sep
                        x: 14
                        y: 4
                        width: parent.width - 28
                        height: 1
                        color: Theme.steel
                    }

                    // Action / submenu row
                    Rectangle {
                        visible: !row.sep
                        anchors.fill: parent
                        color: row.ok && rowMouse.containsMouse ? Theme.steel : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.animMs } }
                    }

                    RowLayout {
                        visible: !row.sep
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 9

                        // Checkbox indicator
                        Rectangle {
                            visible: row.modelData.buttonType === QsMenuButtonType.CheckBox
                            implicitWidth: 10
                            implicitHeight: 10
                            color: "transparent"
                            border.width: 1
                            border.color: row.modelData.checkState !== Qt.Unchecked ? Theme.teal : Theme.dust

                            Rectangle {
                                visible: row.modelData.checkState === Qt.Checked
                                anchors.centerIn: parent
                                width: 6
                                height: 6
                                color: Theme.teal
                            }
                            Rectangle {
                                visible: row.modelData.checkState === Qt.PartiallyChecked
                                anchors.centerIn: parent
                                width: 6
                                height: 2
                                color: Theme.brass
                            }
                        }

                        // Radio indicator
                        Rectangle {
                            visible: row.modelData.buttonType === QsMenuButtonType.RadioButton
                            implicitWidth: 10
                            implicitHeight: 10
                            color: "transparent"
                            border.width: 1
                            border.color: row.modelData.checkState === Qt.Checked ? Theme.copper : Theme.dust

                            Rectangle {
                                visible: row.modelData.checkState === Qt.Checked
                                anchors.centerIn: parent
                                width: 4
                                height: 4
                                color: Theme.copper
                            }
                        }

                        // Optional entry icon
                        IconImage {
                            visible: row.modelData.buttonType === QsMenuButtonType.None && row.modelData.icon !== ""
                            implicitSize: 14
                            source: row.modelData.icon
                            opacity: row.ok ? 0.9 : 0.4
                        }

                        Txt {
                            Layout.fillWidth: true
                            text: row.label
                            elide: Text.ElideRight
                            color: !row.ok ? Theme.dust
                                 : rowMouse.containsMouse ? Theme.ivory
                                 : Theme.ash
                            Behavior on color { ColorAnimation { duration: Theme.animMs } }
                        }

                        Glyph {
                            visible: row.sub
                            path: Icons.chevRight
                            size: 12
                            color: rowMouse.containsMouse ? Theme.ivory : Theme.dust
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        visible: !row.sep
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: row.ok
                        cursorShape: row.ok ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (row.sub) {
                                root.pushSubmenu(row.modelData);
                            } else {
                                row.modelData.triggered();
                                root.dismissed();
                            }
                        }
                    }
                }
            }

            Lb {
                visible: !opener.children || opener.children.values.length === 0
                Layout.leftMargin: 14
                Layout.topMargin: 6
                Layout.bottomMargin: 6
                text: "Loading…"
                color: Theme.dust
            }
        }
    }
}
