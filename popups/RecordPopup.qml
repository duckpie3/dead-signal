import QtQuick
import QtQuick.Layouts
import qs.config
import qs.components
import qs.services

// Live screen recording controls: elapsed timer, target/audio readout, Stop & Save or Discard.
Popup {
    id: root

    panelWidth: 300

    Connections {
        target: Recorder
        function onRecordingChanged() {
            if (!Recorder.recording && !Recorder.stopping) root.dismissed();
        }
        function onStoppingChanged() {
            if (!Recorder.recording && !Recorder.stopping) root.dismissed();
        }
    }

    PopupHeader {
        title: "Recording"
        tint: Theme.rust
        status: Recorder.stopping ? "Saving…" : "Live"
        statusColor: Recorder.stopping ? Theme.brass : Theme.rust
    }

    // ── Live timer ────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        Layout.bottomMargin: 12
        spacing: 12

        Item {
            implicitWidth: 10
            implicitHeight: 10
            Rectangle {
                anchors.centerIn: parent
                width: 8
                height: 8
                color: Theme.rust
                SequentialAnimation on opacity {
                    running: root.open && Recorder.recording && !Recorder.stopping && !Theme.reduceMotion
                    loops: Animation.Infinite
                    NumberAnimation { from: 1.0; to: 0.25; duration: 650; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.25; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                }
            }
        }

        Mono {
            text: Recorder.fmt(Recorder.elapsed)
            font.pixelSize: 28
            font.weight: Font.Medium
            color: Theme.ivory
            Layout.fillWidth: true
        }

        Mono {
            text: Config.recordFps + " FPS"
            color: Theme.dust
            font.pixelSize: 10
            Layout.alignment: Qt.AlignBottom
            Layout.bottomMargin: 4
        }
    }

    Divider {}

    // ── Details ───────────────────────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: 10
        Layout.bottomMargin: 10
        spacing: 7

        KvRow {
            key: "Target"
            value: Recorder.label + (Recorder.recW > 0 ? " · " + Recorder.recW + " × " + Recorder.recH : "")
        }
        KvRow {
            key: "Audio"
            value: Recorder.audioLabel(Recorder.audioMode)
            valueColor: Recorder.audioMode === "none" ? Theme.dust : Theme.teal
        }
        KvRow {
            key: "Output"
            value: Recorder.file !== "" ? Recorder.file.slice(Recorder.file.lastIndexOf("/") + 1) : ""
            valueColor: Theme.ash
        }
    }

    Divider {}

    // ── Actions ───────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        Layout.topMargin: 10
        Layout.bottomMargin: 12
        spacing: 8

        ActionButton {
            Layout.fillWidth: true
            implicitHeight: 28
            label: Recorder.stopping ? "Saving…" : "Stop & Save"
            primary: true
            accent: Theme.ivory
            enabled: !Recorder.stopping
            onClicked: {
                root.dismissed();
                Recorder.stop();
            }
        }

        ActionButton {
            implicitHeight: 28
            label: "Discard"
            accent: Theme.rust
            enabled: !Recorder.stopping
            onClicked: {
                root.dismissed();
                Recorder.discard();
            }
        }
    }
}
