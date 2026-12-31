import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import qs.config
import qs.components
import qs.services

// Full-screen wallpaper picker. The highlighted wallpaper is previewed behind a flat dim,
// with a carousel of chamfered thumbnails in front. Enter applies; the overlay stays open.
PanelWindow {
    id: win

    required property var modelData
    screen: modelData

    readonly property bool isFocusedScreen: Hyprland.focusedMonitor === null
        || Hyprland.monitorFor(modelData) === Hyprland.focusedMonitor
    readonly property bool shown: Wallpapers.open && isFocusedScreen

    // Only instantiate the card pool on monitors that have been focused/opened.
    property bool everActive: false
    Component.onCompleted: if (isFocusedScreen) everActive = true
    onIsFocusedScreenChanged: if (isFocusedScreen) everActive = true

    property real showP: 0
    onShownChanged: {
        if (shown) {
            everActive = true;
            win.scale = Wallpapers.fit;
            win.jumpToCurrent();
            keys.forceActiveFocus();
            hideAnim.stop();
            if (Theme.reduceMotion) { showAnim.stop(); showP = 1; }
            else {
                showAnim.stop();
                showAnim.from = showP;
                showAnim.to = 1;
                showAnim.duration = Math.max(100, Math.round(280 * (1 - showP)));
                showAnim.start();
            }
        } else {
            showAnim.stop();
            if (Theme.reduceMotion) { hideAnim.stop(); showP = 0; }
            else {
                hideAnim.stop();
                hideAnim.from = showP;
                hideAnim.to = 0;
                hideAnim.duration = Math.max(80, Math.round(180 * showP));
                hideAnim.start();
            }
        }
    }

    NumberAnimation { id: showAnim; target: win; property: "showP"; easing.type: Easing.OutCubic }
    NumberAnimation { id: hideAnim; target: win; property: "showP"; easing.type: Easing.InCubic }

    visible: shown || showP > 0.005
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "deadsignal-wallpaper"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // ── State ─────────────────────────────────────────────
    readonly property var items: Wallpapers.items
    readonly property int count: items.length
    property int sel: 0
    property string selPath: ""
    property string scale: "fill"
    property bool applied: false           // shows APPLIED until the selection moves
    property bool animate: false

    readonly property var cur: count > 0 ? items[Math.min(sel, count - 1)] : null
    readonly property var scales: [{ id: "fill", label: "Fill" }, { id: "fit", label: "Fit" }, { id: "tile", label: "Tile" }]

    // Put the highlight on the wallpaper that is set, without sweeping the carousel there.
    function jumpToCurrent() {
        win.animate = false;
        let i = 0;
        for (let k = 0; k < win.count; k++)
            if (win.items[k].path === Wallpapers.current) { i = k; break; }
        win.sel = i;
        win.selPath = win.count > 0 ? win.items[i].path : "";
        win.applied = false;
        Qt.callLater(() => { win.animate = true; });
    }

    // Keep selection aligned with the active wallpaper while closed, or preserve the user's
    // current highlight if a background rescan updates the list while open.
    function syncSelection() {
        if (win.count === 0) {
            win.sel = 0;
            win.selPath = "";
            return;
        }
        if (win.shown && win.selPath !== "") {
            for (let k = 0; k < win.count; k++) {
                if (win.items[k].path === win.selPath) {
                    win.animate = false;
                    win.sel = k;
                    Qt.callLater(() => { win.animate = true; });
                    return;
                }
            }
        }
        win.jumpToCurrent();
    }

    onItemsChanged: win.syncSelection()
    Connections {
        target: Wallpapers
        function onCurrentChanged() {
            if (!win.shown) win.jumpToCurrent();
        }
    }

    function go(delta) {
        if (count === 0) return;
        win.sel = ((win.sel + delta) % count + count) % count;
        win.selPath = win.items[win.sel].path;
        win.applied = false;
    }

    function pick(i) {
        if (count === 0) return;
        win.sel = Math.max(0, Math.min(count - 1, i));
        win.selPath = win.items[win.sel].path;
        win.applied = false;
    }

    function random() {
        if (count < 2) return;
        let i = Math.floor(Math.random() * count);
        if (i === win.sel) i = (i + 1) % count;
        win.pick(i);
    }

    function applyCurrent() {
        if (!cur) return;
        Wallpapers.apply(cur.path, win.scale);
        win.applied = true;
    }

    function cycleScale() {
        const i = scales.findIndex(s => s.id === win.scale);
        win.scale = scales[(i + 1) % scales.length].id;
    }

    // Scrubber: one segment per wallpaper, bucketed beyond 24.
    readonly property int segCount: Math.min(Math.max(count, 1), 24)
    function bucket(i) { return Math.min(segCount - 1, Math.floor(i * segCount / Math.max(count, 1))); }
    readonly property int appliedIndex: {
        for (let k = 0; k < count; k++)
            if (items[k].path === Wallpapers.current) return k;
        return -1;
    }
    readonly property real scrubW: segCount * 14 + (segCount - 1) * 5

    readonly property real cx: Math.round(width / 2)
    readonly property real cy: Math.round(height / 2 - 49)

    // ── Scene ─────────────────────────────────────────────
    FocusScope {
        id: keys
        anchors.fill: parent
        focus: true
        opacity: win.showP
        scale: Theme.reduceMotion ? 1.0 : (0.985 + 0.015 * win.showP)

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Right) win.go(1);
            else if (event.key === Qt.Key_Left) win.go(-1);
            else if (event.key === Qt.Key_Home) win.pick(0);
            else if (event.key === Qt.Key_End) win.pick(Math.max(0, win.count - 1));
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) win.applyCurrent();
            else if (event.key === Qt.Key_R) win.random();
            else if (event.key === Qt.Key_Tab) win.cycleScale();
            else if (event.key === Qt.Key_Escape) Wallpapers.hide();
            else return;
            event.accepted = true;
        }

        // Double-buffered preview of the highlighted wallpaper for smooth crossfades.
        // Crossfades instantaneously via the pre-cached thumbnail (already in QQuickPixmapCache
        // from the carousel), then upgrades silently to full screen resolution once settled.
        Rectangle { anchors.fill: parent; color: Theme.stage }
        Item {
            id: bgCrossfade
            anchors.fill: parent

            readonly property string curPath: win.visible && win.cur ? win.cur.path : ""
            readonly property string fullUrl: curPath !== "" ? Wallpapers.url(curPath) : ""
            readonly property string thumbPath: curPath !== "" ? (Wallpapers.thumbs[curPath] || "") : ""
            readonly property string thumbUrl: thumbPath !== "" ? Wallpapers.url(thumbPath) : ""
            readonly property bool useThumbFast: thumbUrl !== "" && win.scale !== "tile"

            readonly property int screenMax: Math.max(win.width, win.height, win.modelData ? Math.max(win.modelData.width, win.modelData.height) : 1920)
            property int activeSlot: 0
            property string targetUrl: ""
            property bool targetIsThumb: false

            function loadFast(url, isThumb) {
                targetUrl = url;
                targetIsThumb = isThumb;
                if (url === "") {
                    bg0.source = "";
                    bg1.source = "";
                    return;
                }
                if (String(bg0.source) === url && bg0.isThumb === isThumb && bg0.status === Image.Ready) {
                    activeSlot = 0;
                    return;
                }
                if (String(bg1.source) === url && bg1.isThumb === isThumb && bg1.status === Image.Ready) {
                    activeSlot = 1;
                    return;
                }
                const fresh = String(bg0.source) === "" && String(bg1.source) === "";
                const next = fresh ? activeSlot : (activeSlot === 0 ? 1 : 0);
                const img = next === 0 ? bg0 : bg1;
                img.isThumb = isThumb;
                img.sourceSize = isThumb || win.scale === "tile"
                    ? Qt.size(0, 0)
                    : Qt.size(screenMax, screenMax);
                img.source = url;
                if (img.status === Image.Ready) activeSlot = next;
            }

            Timer {
                id: hiResTimer
                interval: 120
                onTriggered: {
                    if (bgCrossfade.curPath === "") return;
                    if (bgCrossfade.useThumbFast) {
                        bgHiRes.source = bgCrossfade.fullUrl;
                    } else {
                        bgCrossfade.loadFast(bgCrossfade.fullUrl, false);
                    }
                }
            }

            function scheduleUpdate() {
                hiResTimer.stop();
                if (curPath === "") {
                    loadFast("", false);
                    bgHiRes.source = "";
                    return;
                }
                if (useThumbFast) {
                    loadFast(thumbUrl, true);
                    if (String(bgHiRes.source) !== fullUrl) hiResTimer.restart();
                } else {
                    bgHiRes.source = "";
                    hiResTimer.restart();
                }
            }

            onCurPathChanged: scheduleUpdate()
            onThumbUrlChanged: if (curPath !== "" && useThumbFast && (!targetIsThumb || targetUrl !== thumbUrl)) scheduleUpdate()
            Connections {
                target: win
                function onScaleChanged() { bgCrossfade.scheduleUpdate(); }
            }

            Image {
                id: bg0
                anchors.fill: parent
                asynchronous: true
                cache: true
                autoTransform: true
                property bool isThumb: false
                opacity: bgCrossfade.activeSlot === 0 && bgCrossfade.curPath !== "" ? 1 : 0
                fillMode: win.scale === "fill" ? Image.PreserveAspectCrop
                        : win.scale === "fit" ? Image.PreserveAspectFit : Image.Tile
                onStatusChanged: if (status === Image.Ready && String(source) === bgCrossfade.targetUrl && isThumb === bgCrossfade.targetIsThumb) bgCrossfade.activeSlot = 0
                Behavior on opacity { NumberAnimation { duration: Theme.animSlow; easing.type: Easing.OutCubic } }
            }
            Image {
                id: bg1
                anchors.fill: parent
                asynchronous: true
                cache: true
                autoTransform: true
                property bool isThumb: false
                opacity: bgCrossfade.activeSlot === 1 && bgCrossfade.curPath !== "" ? 1 : 0
                fillMode: win.scale === "fill" ? Image.PreserveAspectCrop
                        : win.scale === "fit" ? Image.PreserveAspectFit : Image.Tile
                onStatusChanged: if (status === Image.Ready && String(source) === bgCrossfade.targetUrl && isThumb === bgCrossfade.targetIsThumb) bgCrossfade.activeSlot = 1
                Behavior on opacity { NumberAnimation { duration: Theme.animSlow; easing.type: Easing.OutCubic } }
            }
            Image {
                id: bgHiRes
                anchors.fill: parent
                asynchronous: true
                cache: true
                autoTransform: true
                fillMode: win.scale === "fill" ? Image.PreserveAspectCrop
                        : win.scale === "fit" ? Image.PreserveAspectFit : Image.Tile
                sourceSize: Qt.size(bgCrossfade.screenMax, bgCrossfade.screenMax)
                readonly property bool matchesCurrent: bgCrossfade.useThumbFast
                    && bgCrossfade.fullUrl !== ""
                    && String(source) === bgCrossfade.fullUrl
                    && status === Image.Ready
                opacity: matchesCurrent ? (bgCrossfade.activeSlot === 0 ? bg0.opacity : bg1.opacity) : 0
                visible: opacity > 0
            }
        }
        Rectangle { anchors.fill: parent; color: Theme.dim(0.8) }

        // Click outside the cards closes.
        MouseArea {
            anchors.fill: parent
            onClicked: Wallpapers.hide()
        }

        WheelHandler {
            property real acc: 0
            onWheel: event => {
                acc += event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                if (Math.abs(acc) >= 120) {
                    win.go(acc > 0 ? -1 : 1);
                    acc = 0;
                }
            }
        }

        // ── Header ────────────────────────────────────────
        Row {
            x: 40
            y: 32
            spacing: 14

            Row {
                spacing: 8
                anchors.verticalCenter: parent.verticalCenter
                Rectangle { width: 6; height: 6; color: Theme.ash; anchors.verticalCenter: parent.verticalCenter }
                Lb { text: "Wallpapers"; anchors.verticalCenter: parent.verticalCenter }
            }
            Mono { text: Config.wallpaperDir; color: Theme.dust; anchors.verticalCenter: parent.verticalCenter }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 40
            y: 32 - 3
            spacing: 10

            Lb { text: "Scale"; anchors.verticalCenter: parent.verticalCenter }
            Row {
                spacing: 5
                Repeater {
                    model: win.scales
                    ModeTab {
                        required property var modelData
                        label: modelData.label
                        active: win.scale === modelData.id
                        onClicked: win.scale = modelData.id
                    }
                }
            }
        }

        // Single shared chamfer mask texture for all carousel cards (avoids 1 FBO per wallpaper).
        Item {
            id: cardMask
            width: 334
            height: 187
            visible: false
            layer.enabled: true
            Chamfer { anchors.fill: parent; cut: 11; animateColor: false; fillColor: "white" }
        }

        // ── Carousel ──────────────────────────────────────
        Repeater {
            model: win.everActive ? win.count : 0

            WallCard {
                // `index` comes from the Repeater into WallCard's own required property.
                wp: win.items[index]
                rawSlot: {
                    let v = ((index - win.sel) % win.count + win.count) % win.count;
                    if (v > win.count / 2) v -= win.count;
                    return v;
                }
                sharedMask: cardMask
                animate: win.animate
                applied: wp.path === Wallpapers.current
                windowActive: win.visible
                centerX: win.cx
                centerY: win.cy
                onPicked: win.pick(index)
                onActivated: { win.pick(index); win.applyCurrent(); }
            }
        }

        // Nothing to show.
        Column {
            visible: win.count === 0
            x: win.cx - width / 2
            y: win.cy - height / 2
            spacing: 8
            Lb {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Wallpapers.scanning ? "Looking…" : "No images found"
                color: Theme.ash
            }
            Mono {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Config.wallpaperDir
                color: Theme.dust
            }
        }

        // ── Name and details ──────────────────────────────
        Column {
            visible: win.cur !== null
            x: win.cx - width / 2
            y: win.cy + 121
            spacing: 8

            Txt {
                anchors.horizontalCenter: parent.horizontalCenter
                text: win.cur ? win.cur.name : ""
                font.pixelSize: 15
                font.weight: Font.Medium
            }
            Mono {
                anchors.horizontalCenter: parent.horizontalCenter
                color: Theme.ash
                text: win.cur
                    ? [win.cur.res, Wallpapers.sizeText(win.cur.bytes), win.cur.path === Wallpapers.current ? "current" : ""]
                        .filter(s => s !== "").join(" · ")
                    : ""
            }
        }

        // ── Scrubber with prev / next ─────────────────────
        Row {
            visible: win.count > 0
            x: win.cx - win.scrubW / 2
            y: win.cy + 209 + 12 - height
            spacing: 5

            Repeater {
                model: win.segCount
                Rectangle {
                    required property int index
                    readonly property bool here: index === win.bucket(win.sel)
                    anchors.bottom: parent.bottom
                    width: 14
                    height: here ? 12 : 4
                    color: here ? Theme.ivory
                         : (win.appliedIndex >= 0 && index === win.bucket(win.appliedIndex)) ? Theme.teal
                         : Theme.steel
                    Behavior on height { NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.animMs } }
                }
            }
        }

        Repeater {
            model: win.count > 0 ? [-1, 1] : []

            Item {
                id: nav
                required property int modelData
                x: win.cx + (modelData < 0 ? -win.scrubW / 2 - 14 - 36 : win.scrubW / 2 + 14)
                y: win.cy + 197
                width: 36
                height: 36
                activeFocusOnTab: false
                scale: navMouse.pressed ? 0.93 : 1.0
                Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuad } }

                Chamfer { anchors.fill: parent; cut: 6; fillColor: Theme.steel }
                Chamfer {
                    anchors.fill: parent
                    anchors.margins: 1
                    cut: 5
                    fillColor: navMouse.containsMouse ? Theme.panel : Theme.bg
                }
                Glyph {
                    anchors.centerIn: parent
                    path: nav.modelData < 0 ? Icons.chevLeft : Icons.chevRight
                    size: 14
                    stroke: 1.5
                }
                MouseArea {
                    id: navMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.go(nav.modelData)
                }
            }
        }

        // ── Position, bottom left ─────────────────────────
        Row {
            visible: win.count > 0
            x: 40
            y: parent.height - 36 - height
            spacing: 12

            DotText {
                id: idx
                text: String(win.sel + 1).padStart(String(win.count).length, "0")
                pixel: 4
                gap: 2
                lit: Theme.brass
            }
            Lb {
                text: "of " + String(win.count).padStart(2, "0")
                anchors.bottom: parent.bottom
                bottomPadding: 1
            }
        }

        // ── Keys ──────────────────────────────────────────
        Row {
            x: win.cx - width / 2
            y: parent.height - 36 - height
            spacing: 20

            Keycap { key: "←→"; label: "Browse" }
            Keycap { key: "Enter"; label: "Apply" }
            Keycap { key: "R"; label: "Random" }
            Keycap { key: "Tab"; label: "Scale" }
            Keycap { key: "Esc"; label: "Close" }
        }

        Mono {
            anchors.right: parent.right
            anchors.rightMargin: 40
            y: parent.height - 36 - height + 1
            font.pixelSize: 10
            color: win.applied ? Theme.sage : Theme.dust
            Behavior on color { ColorAnimation { duration: Theme.animMs } }
            text: win.applied && win.cur ? "APPLIED · " + win.cur.name.toUpperCase() : "LIVE PREVIEW"
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 360)
            horizontalAlignment: Text.AlignRight
        }
    }
}
