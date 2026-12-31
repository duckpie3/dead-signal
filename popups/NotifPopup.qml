import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Notification center: filter, do-not-disturb, scheduled digest batching, grouped history, and inline reply.
Popup {
    id: root

    panelWidth: 408

    property string filter: "ALL"
    property var replyTarget: null

    readonly property var shown: Notifs.records.filter(r => root.filter === "ALL" || Notifs.categoryOf(r) === root.filter)

    // Newest first; groups ordered by their newest notification.
    readonly property var groups: {
        const out = [];
        const index = {};
        shown.forEach(r => {
            const app = r.n.appName || "System";
            if (!(app in index)) {
                index[app] = out.length;
                out.push({ app: app, items: [] });
            }
            out[index[app]].items.push(r);
        });
        return out;
    }

    function count(cat) {
        return Notifs.records.filter(r => cat === "ALL" || Notifs.categoryOf(r) === cat).length;
    }

    // Blue-grey for messages, copper when anything in the group is critical, ash otherwise.
    function tint(g) {
        if (g.items.some(r => r.critical)) return Theme.copper;
        return Notifs.categoryOf(g.items[0]) === "MSG" ? Theme.teal : Theme.ash;
    }

    onOpenChanged: if (!open) { filter = "ALL"; replyTarget = null; }

    // ── Header ────────────────────────────────────────────
    PopupHeader {
        title: "Notifications"
        tint: Theme.ash
        Layout.bottomMargin: 12

        DotText {
            text: String(Math.min(99, Notifs.total)).padStart(2, "0")
            pixel: 2
            gap: 1
            dimUntil: Notifs.total < 10 ? 1 : 0
            Layout.alignment: Qt.AlignRight
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 14
        Layout.rightMargin: 12
        Layout.bottomMargin: 8
        spacing: 8

        Row {
            spacing: 5
            Repeater {
                model: ["ALL", "MSG", "SYS"]
                ModeTab {
                    required property string modelData
                    hPad: 8
                    label: modelData
                    sub: String(root.count(modelData)).padStart(2, "0")
                    active: root.filter === modelData
                    accent: modelData === "MSG" ? Theme.teal : Theme.copper
                    onClicked: root.filter = modelData
                }
            }
        }

        Item { Layout.fillWidth: true }

        Lb { text: "DND" }

        Row {
            spacing: 4
            ModeTab { label: "Off"; hPad: 8; showLed: false; active: !Notifs.dnd; onClicked: Notifs.dnd = false }
            ModeTab { label: "On"; hPad: 8; showLed: false; accent: Theme.brass; active: Notifs.dnd; onClicked: Notifs.dnd = true }
        }
    }

    // ── Digest batching strip ─────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 14
        Layout.rightMargin: 12
        Layout.bottomMargin: 10
        spacing: 8

        Rectangle {
            implicitWidth: 6
            implicitHeight: 6
            color: Notifs.focusBatching ? Theme.teal
                 : Notifs.digestEnabled ? Theme.brass
                 : Theme.steel
        }
        Lb {
            Layout.fillWidth: true
            elide: Text.ElideRight
            color: Notifs.focusBatching ? Theme.teal
                 : Notifs.digestEnabled ? Theme.ash
                 : Theme.dust
            text: Notifs.focusBatching
                ? ("FOCUS HOLD · RELEASES ON BREAK")
                : Notifs.digestEnabled
                    ? ("DIGEST · NEXT " + Notifs.nextDigestLabel)
                    : "DIGEST OFF · LIVE ALERTS"
        }

        ActionButton {
            visible: Notifs.heldForDigest > 0
            label: "Flush " + Notifs.heldForDigest
            accent: Theme.brass
            onClicked: Notifs.flushDigest("manual")
        }

        Row {
            spacing: 4
            ModeTab {
                label: "Off"
                hPad: 8
                showLed: false
                active: !Notifs.digestEnabled
                onClicked: Pomodoro.requestGuardSetting("digestEnabled", false, "Disable scheduled digests")
            }
            ModeTab {
                label: "On"
                hPad: 8
                showLed: false
                accent: Theme.brass
                active: Notifs.digestEnabled
                onClicked: Pomodoro.requestGuardSetting("digestEnabled", true, "Enable scheduled digests")
            }
        }
    }

    Divider {}

    // ── List ──────────────────────────────────────────────
    Flickable {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(list.implicitHeight + 6, 450)
        contentWidth: width
        contentHeight: list.implicitHeight + 6
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: list
            width: parent.width
            spacing: 0

            Repeater {
                model: root.groups

                ColumnLayout {
                    id: group
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 16
                        Layout.rightMargin: 12
                        Layout.topMargin: 10
                        Layout.bottomMargin: 2
                        spacing: 8

                        Rectangle { implicitWidth: 6; implicitHeight: 6; color: root.tint(group.modelData) }
                        Lb { text: group.modelData.app }
                        Lb { text: String(group.modelData.items.length).padStart(2, "0"); color: Theme.ash }
                        Item { Layout.fillWidth: true }

                        Item {
                            implicitWidth: clearText.implicitWidth + 12
                            implicitHeight: 18

                            Rectangle {
                                anchors.fill: parent
                                color: clearMouse.containsMouse ? Theme.steel : "transparent"
                            }
                            Lb {
                                id: clearText
                                anchors.centerIn: parent
                                text: "Clear"
                                color: clearMouse.containsMouse ? Theme.ivory : Theme.dust
                            }
                            MouseArea {
                                id: clearMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Notifs.dismissApp(group.modelData.app)
                            }
                        }
                    }

                    Repeater {
                        model: group.modelData.items

                        Item {
                            id: row
                            required property var modelData
                            readonly property bool canReply: !!modelData.n.hasInlineReply
                            readonly property bool replying: root.replyTarget === modelData

                            Layout.fillWidth: true
                            implicitHeight: replying ? 88 : 50

                            Rectangle {
                                anchors.fill: parent
                                color: (hover.hovered || row.replying) ? Theme.steel : "transparent"
                                opacity: row.replying ? 0.55 : 1.0
                            }

                            HoverHandler { id: hover }

                            // Click toggles read / unread.
                            MouseArea {
                                id: rowMouse
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                height: 50
                                cursorShape: Qt.PointingHandCursor
                                onClicked: row.modelData.read = !row.modelData.read
                            }

                            Rectangle {
                                x: 16
                                y: 15
                                width: 4
                                height: 4
                                color: row.modelData.read ? "transparent" : root.tint(group.modelData)
                            }

                            ColumnLayout {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.leftMargin: 30
                                anchors.rightMargin: row.canReply ? 66 : 40
                                anchors.topMargin: 8
                                spacing: 1

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Txt {
                                        Layout.fillWidth: true
                                        text: row.modelData.n.summary
                                        color: row.modelData.read ? Theme.ash : Theme.ivory
                                        font.pixelSize: 13
                                        font.weight: row.modelData.read ? Font.Normal : Font.Medium
                                        elide: Text.ElideRight
                                    }
                                    Lb {
                                        visible: row.modelData.batched
                                        text: "HELD"
                                        color: Theme.brass
                                    }
                                    Mono {
                                        text: Notifs.ago(row.modelData.time)
                                        color: Theme.dust
                                        font.pixelSize: 10
                                    }
                                }

                                Txt {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    text: Notifs.plain(row.modelData.n.body).replace(/\s+/g, " ")
                                    color: Theme.dust
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }

                            // Inline reply toggle button (for chat apps supporting inline-reply).
                            IconButton {
                                visible: row.canReply
                                anchors.right: closeButton.left
                                anchors.rightMargin: 4
                                anchors.top: parent.top
                                anchors.topMargin: 8
                                opacity: hover.hovered || row.replying || activeFocus ? 1 : 0
                                path: Icons.reply
                                onClicked: {
                                    if (row.replying) {
                                        root.replyTarget = null;
                                    } else {
                                        root.replyTarget = row.modelData;
                                        replyInput.text = "";
                                        Qt.callLater(() => root.focusField(replyInput));
                                    }
                                }
                            }

                            // Dismiss, visible while the row is hovered.
                            IconButton {
                                id: closeButton
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.top: parent.top
                                anchors.topMargin: 8
                                opacity: hover.hovered || activeFocus ? 1 : 0
                                path: Icons.close
                                onClicked: {
                                    if (row.replying) root.replyTarget = null;
                                    Notifs.dismiss(row.modelData);
                                }
                            }

                            // Inline reply input bar (answer messages without opening chat apps).
                            RowLayout {
                                visible: row.replying
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 30
                                anchors.rightMargin: 12
                                anchors.bottomMargin: 8
                                spacing: 6

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 26

                                    Chamfer { anchors.fill: parent; cut: 3; fillColor: replyInput.activeFocus ? Theme.teal : Theme.steel }
                                    Chamfer { anchors.fill: parent; anchors.margins: 1; cut: 2; fillColor: Theme.bg }

                                    HoverHandler { cursorShape: Qt.IBeamCursor }
                                    TapHandler {
                                        onPressedChanged: if (pressed) root.focusField(replyInput)
                                    }

                                    TextInput {
                                        id: replyInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        verticalAlignment: TextInput.AlignVCenter
                                        activeFocusOnPress: true
                                        selectByMouse: true
                                        color: Theme.ivory
                                        selectionColor: Theme.steel
                                        selectedTextColor: Theme.ivory
                                        font.family: Theme.mono
                                        font.pixelSize: 11
                                        clip: true

                                        cursorDelegate: Rectangle {
                                            width: 2
                                            color: Theme.teal
                                            visible: replyInput.activeFocus
                                        }

                                        Text {
                                            visible: replyInput.text === ""
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: row.modelData.n.inlineReplyPlaceholder || "Reply inline…"
                                            color: Theme.dust
                                            font: replyInput.font
                                        }

                                        Keys.onEscapePressed: event => {
                                            root.replyTarget = null;
                                            event.accepted = true;
                                        }
                                        Keys.onReturnPressed: event => {
                                            if (Notifs.sendReply(row.modelData, replyInput.text)) {
                                                replyInput.text = "";
                                                root.replyTarget = null;
                                            }
                                            event.accepted = true;
                                        }
                                        Keys.onEnterPressed: event => {
                                            if (Notifs.sendReply(row.modelData, replyInput.text)) {
                                                replyInput.text = "";
                                                root.replyTarget = null;
                                            }
                                            event.accepted = true;
                                        }
                                    }
                                }

                                ActionButton {
                                    label: "Send"
                                    primary: true
                                    accent: Theme.teal
                                    onClicked: {
                                        if (Notifs.sendReply(row.modelData, replyInput.text)) {
                                            replyInput.text = "";
                                            root.replyTarget = null;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                visible: root.shown.length === 0
                Layout.fillWidth: true
                Layout.topMargin: 36
                Layout.bottomMargin: 30
                spacing: 8

                Lb {
                    text: "Clear"
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                }
                Txt {
                    text: "Nothing waiting for you."
                    color: Theme.dust
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }

    // ── Footer ────────────────────────────────────────────
    Item {
        Layout.fillWidth: true
        implicitHeight: 36

        Chamfer {
            anchors.fill: parent
            cutTL: 0
            cutBR: 7
            fillColor: Theme.bg
        }
        Rectangle { width: parent.width; height: 1; color: Theme.steel }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 14

            Item {
                implicitWidth: clearAllText.implicitWidth + 12
                implicitHeight: 20

                Rectangle {
                    anchors.fill: parent
                    color: clearAllMouse.containsMouse ? Theme.steel : "transparent"
                }
                Lb {
                    id: clearAllText
                    anchors.centerIn: parent
                    text: "Clear all"
                    color: clearAllMouse.containsMouse ? Theme.ivory : Theme.ash
                }
                MouseArea {
                    id: clearAllMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Notifs.clearAll()
                }
            }

            Item { Layout.fillWidth: true }

            Mono {
                font.pixelSize: 10
                color: Notifs.dnd ? Theme.copper
                     : Notifs.focusBatching ? Theme.teal
                     : Notifs.heldForDigest > 0 ? Theme.brass
                     : Theme.dust
                text: Notifs.dnd ? "DND ON · " + Notifs.held + " HELD"
                    : Notifs.focusBatching ? "FOCUS HOLD · " + Notifs.heldForDigest + " HELD"
                    : Notifs.heldForDigest > 0 ? "DIGEST · " + Notifs.heldForDigest + " HELD"
                    : Notifs.unread + " UNREAD"
            }
        }
    }
}
