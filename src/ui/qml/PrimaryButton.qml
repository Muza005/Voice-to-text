import QtQuick
import QtQuick.Controls.Basic

Button {
    id: b
    property bool secondary: false
    property bool danger: false
    implicitHeight: 40
    leftPadding: 18
    rightPadding: 18
    hoverEnabled: true
    font.pixelSize: 14
    font.weight: Font.DemiBold
    scale: pressed ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
    contentItem: Text {
        text: b.text
        font: b.font
        color: b.secondary ? (b.danger ? Theme.danger : Theme.text) : "white"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        opacity: b.enabled ? 1 : 0.5
    }
    background: Rectangle {
        radius: 11
        color: b.secondary ? (b.hovered ? Theme.tint : "transparent") : Theme.accent
        border.color: b.secondary ? Theme.border2 : "transparent"
        opacity: b.enabled ? (b.hovered && !b.secondary ? 0.9 : 1) : 0.5
    }
}
