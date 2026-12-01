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
    property bool open: false

    implicitWidth: 170
    implicitHeight: 40
    hoverEnabled: true
    Accessible.role: Accessible.ComboBox
    Accessible.name: valueText

    // ---- springs
    Spring { id: ts; stiffness: 500; damping: 18; to: 1; value: 1 }          // field press and bump
    Spring { id: chev; stiffness: 300; damping: 18; to: dd.open ? 1 : 0 }
    Spring { id: hS; stiffness: 300; damping: 23; to: dd.open ? menuCol.implicitHeight + 12 : 0 }
    Spring { id: oS; stiffness: 400; damping: 34; to: dd.open ? 1 : 0 }
    Spring { id: roll; stiffness: 340; damping: 26; to: 1; value: 1 }
    Spring { id: rollW; stiffness: 300; damping: 24; to: (dd.front ? slotB : slotA).implicitWidth }
    Spring { id: hT; stiffness: 620; damping: 36 }
    Spring { id: hB; stiffness: 620; damping: 36 }
    Spring { id: hO; stiffness: 400; damping: 32; to: 0 }
    property int hov: -1

    scale: ts.value
    onPressed: ts.jump(0.965)
    onClicked: open ? close() : openMenu()

    function openMenu() {
        upward = shouldOpenUp()
        open = true
        pop.open()
        hover(index >= 0 ? index : 0, true)
        for (let i = 0; i < rows.count; ++i) rows.itemAt(i).show(true, 50 + i * 45)
    }
    function close() {
        if (!open) return
        open = false
        hov = -1
        hO.to = 0
        const n = rows.count
        for (let i = 0; i < n; ++i) rows.itemAt(i).show(false, (n - 1 - i) * 20)
    }
    function hover(i, snap) {
        if (i < 0 || i >= rows.count || (i === hov && !snap)) return
        const r = rows.itemAt(i), top = r.y, bot = r.y + r.height
        if (snap || hov < 0) { hT.to = top; hB.to = bot; hT.jump(top); hB.jump(bot) }
        else {
            const down = i > hov
            ;(down ? hB : hT).stiffness = 620; (down ? hB : hT).damping = 36
            ;(down ? hT : hB).stiffness = 200; (down ? hT : hB).damping = 20
            hT.to = top; hB.to = bot
        }
        hov = i
        hO.to = 1
    }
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

    property bool upward: false
    function shouldOpenUp() {
        const win = dd.Window.window
        if (!win) return false
        const p = dd.mapToItem(null, 0, 0)
        const need = menuCol.implicitHeight + 12 + 8
        return p.y + dd.height + need > win.height && p.y - need > 0
    }

    background: Rectangle {
        radius: 10
        color: dd.hovered ? Qt.lighter(Theme.surface3, Theme.dark ? 1.12 : 0.98) : Theme.surface3
        border.color: dd.visualFocus || dd.open ? Theme.accentText : Theme.border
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
            if (!open) openMenu(); else hover(Math.max(0, Math.min(rows.count - 1, hov + (e.key === Qt.Key_Down ? 1 : -1))))
        } else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && open && hov >= 0) {
            e.accepted = true; rows.itemAt(hov).choose()
        } else if (e.key === Qt.Key_Escape && open) { e.accepted = true; close() }
    }

    Popup {
        id: pop
        // Right edge under the field (canvas: right 0, top 46), or above it.
        x: dd.width - width
        y: dd.upward ? -height - 6 : dd.height + 6
        width: Math.max(dd.width, menuCol.implicitWidth + 12)
        height: Math.max(0, hS.value)
        padding: 0
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        onClosed: if (dd.open) dd.close()
        // Stays up while the springs close it.
        Connections {
            target: hS
            function onValueChanged() { if (!dd.open && hS.value < 1 && pop.visible) pop.close() }
        }
        enter: null
        exit: null
        opacity: Math.max(0, Math.min(1, oS.value))
        transformOrigin: dd.upward ? Item.Bottom : Item.Top
        background: Rectangle {
            radius: 14
            color: Theme.menu
            border.color: Theme.border2
            transform: Scale {
                origin.x: pop.width / 2
                xScale: 0.9 + 0.1 * Math.max(0, Math.min(1.06, hS.value / Math.max(1, menuCol.implicitHeight + 12)))
            }
        }
        contentItem: Item {
            clip: true
            // hover highlight
            Rectangle {
                x: 6; width: parent.width - 12
                readonly property real ht: Math.min(hT.value, hB.value - 16)
                y: 6 + ht
                height: Math.max(hB.value, ht + 16) - ht
                radius: 10
                color: Theme.dark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.06)
                opacity: Math.max(0, Math.min(1, hO.value)) * pop.opacity
            }
            Column {
                id: menuCol
                x: 6; y: 6
                width: pop.width - 12
                Repeater {
                    id: rows
                    model: dd.model
                    AbstractButton {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool sel: dd.index === index
                        width: menuCol.width
                        implicitWidth: rowLabel.implicitWidth + 20 + 16 + 16
                        height: 38
                        hoverEnabled: true
                        onHoveredChanged: if (hovered && dd.open) dd.hover(index)
                        onClicked: choose()
                        Accessible.role: Accessible.ListItem
                        Accessible.name: modelData.label
                        function choose() { dd.picked(modelData.value); closeLater.restart() }
                        Spring { id: rs; stiffness: 300; damping: 24 }
                        Spring { id: ks; stiffness: 260; damping: 26; to: row.sel ? 1 : 0 }
                        Timer { id: rowT; property bool on: false; onTriggered: rs.to = on ? 1 : 0 }
                        function show(on, ms) { rowT.on = on; rowT.interval = Math.max(1, ms); rowT.restart() }
                        opacity: Math.max(0, Math.min(1, rs.value))
                        transform: Translate { y: (rs.value - 1) * (dd.upward ? -14 : 14) }
                        background: null
                        contentItem: Item {
                            Text {
                                id: rowLabel
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.label
                                color: Theme.text; font.pixelSize: 14
                            }
                            DrawCheck {
                                x: parent.width - width - 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16; height: 16
                                color: Theme.accentText
                                progress: ks.value
                            }
                        }
                    }
                }
            }
        }
    }
    // canvas: a pick closes the menu 0.24 s later, after the tick has drawn
    Timer { id: closeLater; interval: 240; onTriggered: dd.close() }
}
