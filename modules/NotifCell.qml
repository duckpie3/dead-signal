import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Bell, unread count, and batching indicator (DND, Focus Hold, or next scheduled digest time).
// Click opens the notification center.
Cell {
    id: root

    signal toggle()

    interactive: true
    spacing: 7
    onClicked: m => root.toggle()

    readonly property bool quietMode: Notifs.dnd || Notifs.focusBatching
    readonly property bool showDigestSlot: !quietMode && Notifs.digestEnabled && Notifs.heldForDigest > 0
    readonly property bool showUnreadPip: !quietMode && Notifs.unread > 0
        && (!Notifs.digestEnabled || Notifs.unread > Notifs.heldForDigest)

    Glyph {
        path: Icons.bell
        color: root.quietMode ? Theme.dust : Theme.ash
    }

    Mono {
        text: String(Math.min(99, Notifs.unread)).padStart(2, "0")
        color: root.showUnreadPip ? Theme.ivory : Theme.dust
    }

    Lb {
        visible: Notifs.dnd
        text: "DND"
        color: Theme.copper
    }

    Lb {
        visible: !Notifs.dnd && Notifs.focusBatching
        text: "HOLD"
        color: Theme.teal
    }

    Mono {
        visible: root.showDigestSlot
        text: Notifs.nextDigestLabel
        font.pixelSize: 10
        color: Theme.dust
    }

    // 2x2 unread marker, top-left of the cell (hidden during DND and Focus Hold).
    Rectangle {
        visible: root.showUnreadPip
        parent: root
        x: 6
        y: 5
        width: 2
        height: 2
        color: Theme.copper
    }
}
