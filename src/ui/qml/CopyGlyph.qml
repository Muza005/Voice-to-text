import QtQuick
import VoiceToText.Core

// The icon of the canvas copy button (motion kit data-ms-copy): on "on" the copy icon turns away
// (scale to 0.5, -40°, fades fast) and the tick pops in (from 0.4, overshooting) on one 420/18 spring.
// The copy icon itself plays its Lucide animation while the button is hovered.
Item {
    id: g
    property bool on: false
    property int size: 18
    property color color: Theme.text
    property color okColor: Theme.accentText
    implicitWidth: size
    implicitHeight: size

    Spring { id: s; stiffness: 420; damping: 18; to: g.on ? 1 : 0 }
    readonly property real i: Math.max(-0.2, Math.min(1.2, s.value))
    readonly property real ic: Math.max(0, Math.min(1, i))

    Icon {
        anchors.centerIn: parent
        name: "copy"; size: g.size; color: g.color
        opacity: Math.max(0, Math.min(1, 1 - g.i * 1.6))
        scale: 1 - 0.5 * g.ic
        rotation: -40 * g.ic
    }
    DrawCheck {
        anchors.centerIn: parent
        width: g.size; height: g.size
        color: g.okColor
        lineWidth: 2.4
        progress: 1
        opacity: Math.max(0, Math.min(1, g.i * 1.6 - 0.4))
        scale: 0.4 + 0.6 * g.i
    }
}
