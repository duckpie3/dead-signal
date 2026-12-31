import QtQuick
import qs.config
import qs.components

// Greeter selector plate (account / session choice).
ModeTab {
    property string text: ""
    property bool on: false

    label: text
    active: on
    implicitHeight: 24
    cut: 4
    hPad: 9
}
