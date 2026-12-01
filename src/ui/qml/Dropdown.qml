import QtQuick
import QtQuick.Controls.Basic
import VoiceToText.Core

// Spring Dropdown of the canvas (motion kit data-ms-dd), model [{ label, value }]:
// - the menu grows on a 300/23 height spring, fades in on 400/34 and widens from 90 %;
// - rows fall in one after another (0.05 s + 0.045 s each, 300/24), leave in reverse;
// - the hover highlight has two edges: the leading one on 620/36, the trailing one on 200/20;
// - the chosen row's tick draws itself (260/26), the chevron turns on 300/18;
// - the picked value rolls up into the field (340/26) and the field bumps (500/18);
// - it opens upward when there is no room below; the menu closes 0.24 s after a pick.
AbstractButton {
    id: dd
    property var model: []
    property var value
    signal picked(var value)

    readonly property int index: {
        for (let i = 0; i < model.length; ++i) if (model[i].value === value) return i
        return -1
    }
    readonly property string valueText: index >= 0 ? model[index].label : ""
    readonly property bool open: menu.isOpen

    implicitWidth: 170
    implicitHeight: 40
    hoverEnabled: true
    Accessible.role: Accessible.ComboBox
    Accessible.name: valueText

    // ---- springs
    Spring { id: ts; stiffness: 500; damping: 18; to: 1; value: 1 }          // field press and bump
    Spring { id: chev; stiffness: 300; damping: 18; to: dd.open ? 1 : 0 }
    Spring { id: roll; stiffness: 340; damping: 26; to: 1; value: 1 }
    Spring { id: rollW; stiffness: 300; damping: 24; to: (dd.front ? slotB : slotA).implicitWidth }

    scale: ts.value
    onPressed: ts.jump(0.965)
    onClicked: open ? close() : openMenu()

    function openMenu() { menu.openMenu() }
    function close() { menu.closeMenu() }
    // The value rolls in: the old one goes up, the new one comes from below.
    property int front: 0
    property bool firstValue: true
    onValueTextChanged: applyValue()
    function applyValue() {
        if (firstValue) { slotA.text = valueText; firstValue = false; return }
        // nothing shown yet (the model came later, e.g. the microphones): just put it there (D-093)
        if ((front ? slotB : slotA).text.length === 0) { const s = front ? slotB : slotA; s.text = valueText; rollW.jump(s.implicitWidth); return }
        front = front ^ 1
        ;(front ? slotB : slotA).text = valueText
        roll.jump(0); roll.to = 1
        ts.jump(0.955)
    }
    Component.onCompleted: if (firstValue) applyValue()

    background: Rectangle {
        radius: 10
        // Settings:37 — hover: border #5a606b, fill #252a33 (D-066)
        color: dd.hovered && !dd.open ? (Theme.dark ? "#252a33" : Qt.darker(Theme.surface3, 1.03)) : Theme.surface3
        border.color: dd.visualFocus || dd.open ? Theme.accentText : dd.hovered ? (Theme.dark ? "#5a606b" : Theme.border2) : Theme.border
    }
    contentItem: Item {
        // the rolling value
        Item {
            x: 14
            width: Math.min(rollW.value, dd.width - 14 - 40)
            height: 20
            anchors.verticalCenter: parent.verticalCenter
            clip: true
            Text {
                id: slotA
                color: Theme.text; font.pixelSize: 14; font.weight: Font.Medium
                readonly property real r: dd.front === 0 ? roll.value : 1 - roll.value
                opacity: Math.max(0, Math.min(1, r))
                y: dd.front === 0 ? (1 - roll.value) * 20 : -roll.value * 20
                height: 20; verticalAlignment: Text.AlignVCenter
            }
            Text {
                id: slotB
                color: Theme.text; font.pixelSize: 14; font.weight: Font.Medium
                readonly property real r: dd.front === 1 ? roll.value : 1 - roll.value
                opacity: Math.max(0, Math.min(1, r))
                y: dd.front === 1 ? (1 - roll.value) * 20 : -roll.value * 20
                height: 20; verticalAlignment: Text.AlignVCenter
            }
        }
        Icon {
            x: parent.width - width - 12
            anchors.verticalCenter: parent.verticalCenter
            name: "chevron-down"; size: 16; color: Theme.text
            rotation: 180 * chev.value
        }
    }

    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Down || e.key === Qt.Key_Up) {
            e.accepted = true
            if (!open) openMenu(); else menu.moveHover(e.key === Qt.Key_Down ? 1 : -1)
        } else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && open && menu.hoverIndex >= 0) {
            e.accepted = true; menu.activate()
        } else if (e.key === Qt.Key_Escape && open) { e.accepted = true; close() }
    }

    SpringMenu {
        id: menu
        // right edge under the field (canvas: right 0, top 46), or above it
        alignRight: true
        gap: 6
        minWidth: dd.width
        model: dd.model
        ticks: true
        current: dd.value
        shadowAlpha: 0.5
        onPicked: (v) => dd.picked(v)
    }
}
