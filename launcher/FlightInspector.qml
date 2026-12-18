import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Right-hand live telemetry & detail pane for the Flight Strip launcher.
// Adapts to apps, commands/actions, open windows, clipboard entries, and themes.
Item {
    id: root

    property string mode: "apps"
    property var item: null
    property var clipEntry: null
    property string emojiCat: "smileys"
    property string fallbackCmd: ""

    readonly property var catColors: ({
        "NET": Theme.teal, "DEV": Theme.brass, "MEDIA": Theme.sage,
        "SYS": Theme.ash, "WIN": Theme.teal, "CMD": Theme.copper, "CALC": Theme.brass
    })

    function sectionColor(sec) {
        if (sec === "Recording") return Theme.rust;
        if (sec === "Capture") return Theme.copper;
        if (sec === "Focus") return Theme.brass;
        if (sec === "Wallpaper" || sec === "Appearance") return Theme.teal;
        return Theme.ash;
    }

    function ageMs(ms) {
        if (!ms || ms <= 0) return "Never";
        const s = Math.max(0, Math.floor((Date.now() - ms) / 1000));
        if (s < 60) return "Just now";
        if (s < 3600) return Math.floor(s / 60) + "m ago";
        if (s < 86400) return Math.floor(s / 3600) + "h ago";
        return Math.floor(s / 86400) + "d ago";
    }

    function shortExec(s) {
        if (!s) return "--";
        const clean = s.replace(/%[a-zA-Z]/g, "").trim();
        const first = clean.split(/\s+/)[0] || clean;
        const slash = first.lastIndexOf("/");
        return slash >= 0 ? first.slice(slash + 1) : first;
    }

    function rgb(hex) {
        if (!hex || hex.length < 4) return [0, 0, 0];
        let h = hex.slice(1);
        if (h.length === 3) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
        const n = parseInt(h, 16);
        return [n >> 16, (n >> 8) & 255, n & 255];
    }

    function bytes(n) { return n < 1024 ? n + " B" : (n / 1024).toFixed(1) + " KB"; }

    // Recessed Void-tinted backdrop with a 1 px steel spine on the left.
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        opacity: 0.55
    }
    Rectangle {
        x: 0; y: 0; width: 1; height: parent.height
        color: Theme.steel
    }

    // ── Empty / no match ──────────────────────────────────
    ColumnLayout {
        visible: root.mode !== "clip" && !root.item
        anchors.centerIn: parent
        spacing: 10
        opacity: 0.7

        Emblem {
            Layout.alignment: Qt.AlignHCenter
            pixel: 3
            gap: 2
        }
        Lb {
            Layout.alignment: Qt.AlignHCenter
            text: root.fallbackCmd !== "" ? "Shell fallback ready" : "No selection"
            color: Theme.dust
        }
    }

    // ── Apps & Open Windows ───────────────────────────────
    ColumnLayout {
        visible: (root.mode === "apps" || root.mode === "win") && !!root.item
        anchors { fill: parent; margins: 16; leftMargin: 18 }
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            Rectangle {
                implicitWidth: 6; implicitHeight: 6
                color: root.item ? (root.catColors[root.item.cat] || Theme.ash) : Theme.ash
            }
            Lb {
                text: root.mode === "win" ? "Window" : (root.item ? root.item.cat : "")
                color: Theme.ash
                Layout.fillWidth: true
            }
            Mono {
                visible: root.item && (root.item.appId || "") !== ""
                text: root.item ? (root.item.appId || "") : ""
                font.pixelSize: 9
                color: Theme.dust
                elide: Text.ElideRight
                Layout.maximumWidth: 140
            }
        }

        Item { Layout.fillHeight: true }

        // Hero framed chamfered tile with subtle registration ticks.
        Item {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 74
            implicitHeight: 74

            // Corner ticks
            Rectangle { x: 0; y: 0; width: 6; height: 1; color: Theme.steel }
            Rectangle { x: 0; y: 0; width: 1; height: 6; color: Theme.steel }
            Rectangle { anchors.right: parent.right; y: 0; width: 6; height: 1; color: Theme.steel }
            Rectangle { anchors.right: parent.right; y: 0; width: 1; height: 6; color: Theme.steel }
            Rectangle { x: 0; anchors.bottom: parent.bottom; width: 6; height: 1; color: Theme.steel }
            Rectangle { x: 0; anchors.bottom: parent.bottom; width: 1; height: 6; color: Theme.steel }
            Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 6; height: 1; color: Theme.copper }
            Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 1; height: 6; color: Theme.copper }

            AppTile {
                anchors.centerIn: parent
                size: 56
                cut: 8
                iconRatio: 0.62
                iconName: root.item ? (root.item.icon || "") : ""
                letter: root.item ? (root.item.tile || "") : ""
                tileBg: Theme.panel
                frameColor: Theme.steel
                framed: true
                letterColor: Theme.ivory
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Txt {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.item ? root.item.name : ""
                font.pixelSize: 14
                font.weight: Font.Medium
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Txt {
                visible: text !== ""
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.item ? (root.item.desc || "") : ""
                font.pixelSize: 11
                color: Theme.ash
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                lineHeight: 1.25
            }
        }

        Item { Layout.fillHeight: true }

        Divider {}

        // App telemetry rows
        ColumnLayout {
            visible: root.mode === "apps" && !!root.item && !root.item.isFallback
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Lb { text: "Usage"; Layout.fillWidth: true }
                SegMeter {
                    count: 5
                    filled: root.item ? (root.item.rel || 0) : 0
                    segW: 4
                    segH: 8
                    onColor: Theme.brass
                }
                Mono {
                    text: root.item ? String(root.item.uses || 0) : "0"
                    font.pixelSize: 10
                    color: Theme.ash
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Lb { text: "Last run"; Layout.fillWidth: true }
                Mono {
                    text: root.item ? root.ageMs(root.item.lastUsed || 0) : "Never"
                    font.pixelSize: 10
                    color: Theme.ivory
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Lb { text: "Exec"; Layout.fillWidth: true }
                Mono {
                    text: root.item ? root.shortExec(root.item.exec || "") : "--"
                    font.pixelSize: 10
                    color: Theme.ash
                    elide: Text.ElideRight
                    Layout.maximumWidth: 180
                }
            }
        }

        // Window telemetry rows
        ColumnLayout {
            visible: root.mode === "win" && !!root.item
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Lb { text: "Class"; Layout.fillWidth: true }
                Mono {
                    text: root.item ? (root.item.appId || "--") : "--"
                    font.pixelSize: 10
                    color: Theme.ivory
                    elide: Text.ElideRight
                    Layout.maximumWidth: 180
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Lb { text: "Action"; Layout.fillWidth: true }
                Mono { text: "Focus window"; font.pixelSize: 10; color: Theme.teal }
            }
        }
    }

    // ── Command / Actions (`>`) ───────────────────────────
    ColumnLayout {
        visible: root.mode === "cmd" && !!root.item
        anchors { fill: parent; margins: 16; leftMargin: 18 }
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            Rectangle {
                implicitWidth: 6; implicitHeight: 6
                color: root.item && root.item.action ? root.sectionColor(root.item.section) : Theme.copper
            }
            Lb {
                text: root.item && root.item.action ? root.item.section : "Shell command"
                color: Theme.ash
                Layout.fillWidth: true
            }
        }

        Item { Layout.fillHeight: true }

        Item {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 64
            implicitHeight: 64

            Chamfer { anchors.fill: parent; cut: 8; fillColor: Theme.steel }
            Chamfer { anchors.fill: parent; anchors.margins: 1; cut: 7; fillColor: Theme.panel }
            Rectangle {
                x: 8; y: 1; width: parent.width - 16; height: 2
                color: root.item && root.item.action ? root.sectionColor(root.item.section) : Theme.copper
            }

            Glyph {
                visible: !!(root.item && root.item.action && root.item.icon)
                anchors.centerIn: parent
                path: (root.item && root.item.icon) ? root.item.icon : ""
                size: 24
                color: Theme.ivory
            }
            Mono {
                visible: !(root.item && root.item.action)
                anchors.centerIn: parent
                text: ">_"
                font.pixelSize: 18
                color: Theme.copper
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Txt {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.item ? root.item.name : ""
                font.pixelSize: 14
                font.weight: Font.Medium
                wrapMode: Text.Wrap
                maximumLineCount: 2
            }
            Txt {
                visible: text !== ""
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.item ? (root.item.desc || "") : ""
                font.pixelSize: 11
                color: Theme.ash
                wrapMode: Text.Wrap
                maximumLineCount: 3
                lineHeight: 1.25
            }
        }

        Item { Layout.fillHeight: true }

        readonly property bool hasMeta: !!(root.item && (root.item.key || !(root.item.action)
            || (root.item.section === "Capture" || root.item.section === "Recording" || root.item.section === "Wallpaper")))

        Divider { visible: parent.hasMeta }

        ColumnLayout {
            visible: parent.hasMeta
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                visible: !!(root.item && root.item.key)
                Layout.fillWidth: true
                Lb { text: "Keybind"; Layout.fillWidth: true }
                Mono { text: root.item && root.item.key ? root.item.key : ""; font.pixelSize: 10; color: Theme.brass }
            }
            RowLayout {
                visible: !!(root.item && root.item.action && (root.item.section === "Capture" || root.item.section === "Recording" || root.item.section === "Wallpaper"))
                Layout.fillWidth: true
                Lb { text: "Path"; Layout.fillWidth: true }
                Mono {
                    text: !root.item ? ""
                        : root.item.section === "Capture" ? Config.screenshotDir
                        : root.item.section === "Recording" ? Config.recordingDir
                        : Config.wallpaperDir
                    font.pixelSize: 10
                    color: Theme.ash
                    elide: Text.ElideMiddle
                    Layout.maximumWidth: 180
                }
            }
            RowLayout {
                visible: !(root.item && root.item.action)
                Layout.fillWidth: true
                Lb { text: "Runner"; Layout.fillWidth: true }
                Mono { text: "sh -c"; font.pixelSize: 10; color: Theme.copper }
            }
        }
    }

    // ── Clipboard Inspector (`#`) ─────────────────────────
    ColumnLayout {
        id: clipPane
        visible: root.mode === "clip" && !!root.clipEntry && root.clipEntry.id !== ""
        anchors { fill: parent; margins: 16; leftMargin: 18 }
        spacing: 10

        readonly property var e: root.clipEntry || ({ id: "", kind: "TEXT", preview: "", text: "", pinned: false, ts: 0, size: "" })
        readonly property bool isImg: e.kind === "IMG"
        readonly property bool isColor: e.kind === "COLOR"
        readonly property bool loaded: Clip.fullFor === e.id
        readonly property string body: e.pinned ? e.text : (loaded ? Clip.full : e.preview)
        readonly property string thumb: isImg && Clip.thumbs[e.id] !== undefined ? Clip.thumbs[e.id] : ""

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            Rectangle {
                implicitWidth: 6; implicitHeight: 6
                color: clipPane.e.pinned ? Theme.copper : Theme.teal
            }
            Lb {
                text: ({ TEXT: "Text", LINK: "Link", CODE: "Code", IMG: "Image", COLOR: "Colour" })[clipPane.e.kind] || "Clipboard"
                color: Theme.ash
                Layout.fillWidth: true
            }
            Lb {
                visible: clipPane.e.pinned
                text: "Pinned"
                color: Theme.copper
            }
        }

        // Center non-text previews (images and colour swatches) vertically.
        Item {
            visible: clipPane.isImg || clipPane.isColor
            Layout.fillHeight: true
        }

        // Large image preview
        Item {
            visible: clipPane.isImg
            Layout.fillWidth: true
            implicitHeight: 132
            Chamfer { anchors.fill: parent; cut: 6; fillColor: Theme.steel }
            Chamfer { anchors.fill: parent; anchors.margins: 1; cut: 5; fillColor: Theme.panel }
            Image {
                anchors.fill: parent
                anchors.margins: 6
                source: clipPane.thumb !== "" ? "file://" + clipPane.thumb : ""
                fillMode: Image.PreserveAspectFit
                smooth: true
                asynchronous: true
            }
        }

        // Large colour swatch
        ColumnLayout {
            visible: clipPane.isColor
            Layout.fillWidth: true
            spacing: 8
            Item {
                Layout.fillWidth: true
                implicitHeight: 74
                Chamfer { anchors.fill: parent; cut: 6; fillColor: Theme.steel }
                Chamfer {
                    anchors.fill: parent
                    anchors.margins: 1
                    cut: 5
                    fillColor: clipPane.isColor ? clipPane.e.preview : "transparent"
                }
            }
            Mono {
                text: clipPane.isColor ? clipPane.e.preview.toUpperCase() : ""
                font.pixelSize: 15
                font.weight: Font.Medium
                color: Theme.ivory
            }
            Mono {
                text: clipPane.isColor ? "rgb(" + root.rgb(clipPane.e.preview).join(", ") + ")" : ""
                font.pixelSize: 10
                color: Theme.ash
            }
        }

        Item {
            visible: clipPane.isImg || clipPane.isColor
            Layout.fillHeight: true
        }

        // Full text preview
        Item {
            visible: !clipPane.isImg && !clipPane.isColor
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 110

            Chamfer { anchors.fill: parent; cut: 6; fillColor: Theme.panel }
            Text {
                anchors.fill: parent
                anchors.margins: 10
                text: clipPane.body
                color: Theme.ivory
                font.family: Theme.mono
                font.pixelSize: 11
                lineHeight: 1.4
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                clip: true
            }
        }

        Divider {}

        RowLayout {
            Layout.fillWidth: true
            Lb { text: "Size"; Layout.fillWidth: true }
            Mono {
                font.pixelSize: 10
                text: clipPane.isImg ? clipPane.e.size
                    : clipPane.e.pinned ? root.bytes(clipPane.e.text.length)
                    : clipPane.loaded ? root.bytes(Clip.fullBytes) : "--"
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Lb { text: "Copied"; Layout.fillWidth: true }
            Mono {
                font.pixelSize: 10
                color: Theme.ash
                text: clipPane.e.ts ? Clip.age(clipPane.e.ts) + " ago" : "--"
            }
        }
    }

    // ── Emoji Inspector (`:`) ─────────────────────────────
    ColumnLayout {
        id: emojiPane
        visible: root.mode === "emoji" && !!root.item
        anchors { fill: parent; margins: 16; leftMargin: 18 }
        spacing: 12

        readonly property var e: root.item || ({ ch: "", name: "", code: "", skin: false, group: 0 })
        readonly property string catLabel: {
            const found = Emoji.categories.find(c => c.groups && c.groups.indexOf(emojiPane.e.group) >= 0);
            return found ? found.name : "Emoji";
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            Rectangle { implicitWidth: 6; implicitHeight: 6; color: Theme.brass }
            Lb { text: emojiPane.catLabel; color: Theme.ash; Layout.fillWidth: true }
            Mono {
                visible: (emojiPane.e.code || "") !== ""
                text: ":" + (emojiPane.e.code || "") + ":"
                font.pixelSize: 9
                color: Theme.dust
                elide: Text.ElideRight
                Layout.maximumWidth: 145
            }
        }

        Item { Layout.fillHeight: true }

        // Hero chamfered emoji stage with matching corner ticks.
        Item {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 82
            implicitHeight: 82

            Rectangle { x: 0; y: 0; width: 6; height: 1; color: Theme.steel }
            Rectangle { x: 0; y: 0; width: 1; height: 6; color: Theme.steel }
            Rectangle { anchors.right: parent.right; y: 0; width: 6; height: 1; color: Theme.steel }
            Rectangle { anchors.right: parent.right; y: 0; width: 1; height: 6; color: Theme.steel }
            Rectangle { x: 0; anchors.bottom: parent.bottom; width: 6; height: 1; color: Theme.steel }
            Rectangle { x: 0; anchors.bottom: parent.bottom; width: 1; height: 6; color: Theme.steel }
            Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 6; height: 1; color: Theme.copper }
            Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 1; height: 6; color: Theme.copper }

            Chamfer {
                anchors.centerIn: parent
                width: 66
                height: 66
                cut: 8
                fillColor: Theme.steel
            }
            Chamfer {
                anchors.centerIn: parent
                width: 64
                height: 64
                cut: 7
                fillColor: Theme.panel
            }

            Text {
                anchors.centerIn: parent
                text: root.mode === "emoji" && root.item ? Emoji.glyph(emojiPane.e) : ""
                font.family: "Noto Color Emoji"
                font.pixelSize: 38
            }
        }

        Txt {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: emojiPane.e.name || "—"
            font.pixelSize: 14
            font.weight: Font.Medium
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Item { Layout.fillHeight: true }

        Divider {}

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Lb { text: "Codepoint"; Layout.fillWidth: true }
                Mono {
                    text: root.mode === "emoji" && root.item ? Emoji.codepoints(emojiPane.e.ch) : ""
                    font.pixelSize: 10
                    color: Theme.ivory
                }
            }

            RowLayout {
                visible: (emojiPane.e.code || "") !== ""
                Layout.fillWidth: true
                Lb { text: "Shortcode"; Layout.fillWidth: true }
                Mono {
                    text: ":" + (emojiPane.e.code || "") + ":"
                    font.pixelSize: 10
                    color: Theme.ash
                    elide: Text.ElideRight
                    Layout.maximumWidth: 175
                }
            }

            RowLayout {
                visible: !!emojiPane.e.skin
                Layout.fillWidth: true
                Lb { text: "Tone"; Layout.fillWidth: true }
                Row {
                    spacing: 4
                    Repeater {
                        model: ["#8A8985", "#C9B7A0", "#B79C7E", "#9A7B5D", "#7B5B44", "#4F3A2C"]
                        Item {
                            id: eTone
                            required property int index
                            required property string modelData
                            width: 18
                            height: 18
                            activeFocusOnTab: true

                            Rectangle {
                                anchors.fill: parent
                                color: "transparent"
                                border.width: 1
                                border.color: Emoji.tone === eTone.index ? Theme.ivory : Theme.steel
                            }
                            Rectangle { x: 2; y: 2; width: 14; height: 14; color: eTone.modelData }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Emoji.setTone(eTone.index)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Theme Inspector (`~`) ─────────────────────────────
    ColumnLayout {
        id: themePane
        visible: root.mode === "theme" && !!root.item && !!root.item.theme
        anchors { fill: parent; margins: 16; leftMargin: 18 }
        spacing: 12

        readonly property var t: (root.item && root.item.theme) ? root.item.theme : Themes.palette
        readonly property bool isActive: root.item && Themes.palette.id === root.item.id

        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            Rectangle { implicitWidth: 6; implicitHeight: 6; color: themePane.t.copper }
            Lb { text: "Theme preview"; color: Theme.ash; Layout.fillWidth: true }
            Lb { visible: themePane.isActive; text: "Active"; color: Theme.teal }
        }

        Item { Layout.fillHeight: true }

        // Large miniature Dead Signal desktop card rendered in the selected theme's colours.
        Item {
            Layout.fillWidth: true
            implicitHeight: 112

            Rectangle { anchors.fill: parent; color: themePane.t.stage; border.width: 1; border.color: Theme.steel }
            // Mini bar
            Rectangle { x: 8; y: 8; width: parent.width - 16; height: 16; color: themePane.t.bg }
            Rectangle { x: 12; y: 11; width: 22; height: 10; color: themePane.t.steel }
            Rectangle { x: 12; y: 11; width: 22; height: 2; color: themePane.t.copper }
            Rectangle { x: 40; y: 14; width: 48; height: 3; color: themePane.t.ivory }
            Rectangle { anchors.right: parent.right; anchors.rightMargin: 14; y: 13; width: 24; height: 5; color: themePane.t.brass }
            // Mini popup
            Rectangle { x: 18; y: 32; width: parent.width - 36; height: 68; color: themePane.t.panel; border.width: 1; border.color: themePane.t.steel }
            Rectangle { x: 26; y: 40; width: 64; height: 4; color: themePane.t.ivory }
            Rectangle { x: 26; y: 49; width: 110; height: 3; color: themePane.t.ash }
            Rectangle { x: 26; y: 62; width: 92; height: 6; color: themePane.t.teal }
            Rectangle { x: 26; y: 74; width: 58; height: 6; color: themePane.t.sage }
            Rectangle { x: 92; y: 74; width: 28; height: 6; color: themePane.t.rust }
            Rectangle { x: 128; y: 74; width: 32; height: 6; color: themePane.t.copper }
        }

        Txt {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.item ? root.item.label : ""
            font.pixelSize: 14
            font.weight: Font.Medium
            elide: Text.ElideRight
        }

        Item { Layout.fillHeight: true }

        Divider {}

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 12
            rowSpacing: 6

            Repeater {
                model: [
                    { k: "Copper", c: themePane.t.copper },
                    { k: "Teal",   c: themePane.t.teal },
                    { k: "Brass",  c: themePane.t.brass },
                    { k: "Sage",   c: themePane.t.sage },
                    { k: "Rust",   c: themePane.t.rust },
                    { k: "Ivory",  c: themePane.t.ivory }
                ]
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        implicitWidth: 10; implicitHeight: 10
                        color: modelData.c
                        border.width: 1; border.color: Theme.steel
                    }
                    Lb { text: modelData.k; Layout.fillWidth: true }
                    Mono { text: String(modelData.c).toUpperCase(); font.pixelSize: 9; color: Theme.dust }
                }
            }
        }
    }
}
