import QtQuick
import QtQuick.Controls.Basic
import VoiceToText.Core

// Toggle Switch from design/motion/toggle-switch.html: knob on a 320/18 spring, a 300/20 squash
// that stretches the knob up to 10 px, track colour mixes into the accent (never green).
// Not checkable: "checked" always follows its owner's setting (a self-toggling button stopped
// following it after a click); a click only asks to flip.
AbstractButton {
    id: sw
    signal flip(bool value)
    onClicked: flip(!checked)
    implicitWidth: 52
    implicitHeight: 32
    Accessible.role: Accessible.CheckBox
    Accessible.checked: checked

    Spring { id: p; stiffness: 320; damping: 18; to: sw.checked ? 1 : 0 }
    Spring { id: w; stiffness: 300; damping: 20; to: 0 }
    onCheckedChanged: { w.jump(0); w.kick(60) }

    readonly property real pc: Math.max(0, Math.min(1, p.value))
    readonly property real grow: Math.max(0, Math.min(1, w.value)) * 10

    background: Rectangle {
        radius: 16
        color: Qt.tint(Theme.track, Qt.alpha(Theme.accent, sw.pc))
    }
    contentItem: Item {
        Rectangle {
            y: 3
            height: 26
            radius: 13
            color: "white"
            width: 26 + sw.grow
            x: 3 + (sw.checked ? p.value * 20 - sw.grow * sw.pc : p.value * 20)
        }
    }
}
