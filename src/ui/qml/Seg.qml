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
    // Sizes from the canvas: modes 40 px tabs with 20 px sides and 14 px text; small groups 26 px.
    property int pad: tabHeight >= 36 ? 4 : 3
    property int sidePad: tabHeight >= 36 ? 20 : 11
    property int gap: 2
    property int fontSize: tabHeight >= 36 ? 14 : 12
    property int fontWeight: Font.DemiBold
    property bool outline: false     // selected tab as a tinted outline (paraphrase strength) instead of a fill
    property int pillRadius: tabHeight >= 36 ? 9 : 7
    signal picked(var value)

    readonly property int index: {
        for (let i = 0; i < model.length; ++i) if (model[i].value === value) return i
        return -1
    }

    implicitHeight: tabHeight + pad * 2
    implicitWidth: row.implicitWidth + pad * 2
    radius: tabHeight >= 36 ? 12 : 10
    color: Theme.bg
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
        x: root.pad + a.value
        y: root.pad
        width: Math.max(0, b.value - a.value)
        height: root.tabHeight
        radius: root.pillRadius
        color: root.outline ? Theme.tint : Theme.accent
        border.width: root.outline ? 1 : 0
        border.color: Theme.accentText
    }
    Row {
        id: row
        x: root.pad; y: root.pad
        spacing: root.gap
        width: root.fill ? root.width - root.pad * 2 : implicitWidth
        Repeater {
            id: rep
            model: root.model
            delegate: AbstractButton {
                id: tab
                required property var modelData
                required property int index
                width: root.fill ? (row.width - root.gap * (root.model.length - 1)) / root.model.length : implicitWidth
                implicitWidth: label.implicitWidth + root.sidePad * 2
                height: root.tabHeight
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.label
                Accessible.checked: root.index === index
                onClicked: root.picked(modelData.value)   // the owner stores it; value stays bound
                onWidthChanged: Qt.callLater(root.place, true)
                contentItem: Text {
                    id: label
                    text: tab.modelData.label
                    font.pixelSize: root.fontSize
                    font.weight: root.fontWeight
                    color: root.index === tab.index ? (root.outline ? Theme.accentText : "white") : (tab.hovered ? Theme.text : Theme.muted)
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 180 } }
                }
                hoverEnabled: true
                background: null
            }
        }
    }
}
