import QtQuick
import QtQuick.Controls.Basic
import VoiceToText.Core

// Check box from the History board: rounded, outlined; checked fills with the accent and a white
// tick, with a small spring.
CheckBox {
    id: cb
    padding: 0
    spacing: 0
    implicitWidth: 20
    implicitHeight: 20
    indicator: Rectangle {
        width: 20; height: 20; radius: 6
        color: cb.checked ? Theme.accent : Theme.bg
        border.width: cb.checked ? 0 : 2
        border.color: Theme.dark ? "#5a606b" : "#b8b4ab"
        scale: cb.pressed ? 0.85 : cb.checked ? 1.08 : 1
        Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutBack; easing.overshoot: 3 } }
        Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 200 } }
        Icon { anchors.centerIn: parent; name: "check"; size: 13; color: "white"; visible: cb.checked }
    }
    contentItem: Item {}
}
