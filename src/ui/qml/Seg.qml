import QtQuick
import QtQuick.Controls.Basic
import VoiceToText.Core

// Tab Pill from design/motion/tab-pill.html: the leading edge of the pill moves on a stiff
// 620/40 spring, the trailing edge on a soft 170/19 one, so the pill stretches toward the new tab.
Rectangle {
    id: root
    property var model: []          // [{ label, value }]
    property var value
    property bool fill: false       // tabs share the width equally
    property int tabHeight: 32
    signal picked(var value)

    readonly property int index: {
        for (let i = 0; i < model.length; ++i) if (model[i].value === value) return i
        return -1
    }

    implicitHeight: tabHeight + 8
    implicitWidth: row.implicitWidth + 8
    radius: 12
    color: Theme.surface
    border.color: Theme.border

    Spring { id: a }
    Spring { id: b }
    property int cur: -1

    function place(snap) {
        const btn = rep.itemAt(index)
        if (!btn) return
        const left = btn.x, right = btn.x + btn.width
        if (snap || cur < 0) { a.to = left; b.to = right; a.jump(left); b.jump(right) }
        else if (index > cur) { b.stiffness = 620; b.damping = 40; a.stiffness = 170; a.damping = 19; a.to = left; b.to = right }
        else { a.stiffness = 620; a.damping = 40; b.stiffness = 170; b.damping = 19; a.to = left; b.to = right }
        cur = index
    }
    onIndexChanged: place(false)
    onWidthChanged: Qt.callLater(place, true)
    Component.onCompleted: Qt.callLater(place, true)

    Rectangle {
        visible: root.index >= 0
        x: 4 + a.value
        y: 4
        width: Math.max(0, b.value - a.value)
        height: root.tabHeight
        radius: 9
        color: Theme.accent
    }
    Row {
        id: row
        x: 4; y: 4
        width: root.fill ? root.width - 8 : implicitWidth
        Repeater {
            id: rep
            model: root.model
            delegate: AbstractButton {
                id: tab
                required property var modelData
                required property int index
                width: root.fill ? row.width / root.model.length : implicitWidth
                implicitWidth: label.implicitWidth + 28
                height: root.tabHeight
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.label
                Accessible.checked: root.index === index
                onClicked: { root.value = modelData.value; root.picked(modelData.value) }
                onWidthChanged: Qt.callLater(root.place, true)
                contentItem: Text {
                    id: label
                    text: tab.modelData.label
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: root.index === tab.index ? "white" : Theme.muted
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    Behavior on color { ColorAnimation { duration: 180 } }
                }
                background: null
            }
        }
    }
}
