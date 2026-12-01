import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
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
    // Two kinds on the canvas: the tab pill (data-ms-tabs, edges on two springs that stretch it
    // toward the new tab) and the segmented control (data-ms-seg: one 300/20 spring, the pill
    // squashes with its speed). squash: true is the second.
    property bool squash: false
    // Tab pill springs: the leading edge, then the trailing one (canvas data-springs).
    property var springs: [620, 40, 170, 19]
    signal picked(var value)

    readonly property int index: {
        for (let i = 0; i < model.length; ++i) if (model[i].value === value) return i
        return -1
    }

    // canvas: padding plus a 1 px border around the tabs
    implicitHeight: tabHeight + pad * 2 + 2
    implicitWidth: row.implicitWidth + pad * 2 + 2
    property int boxRadius: tabHeight >= 36 ? 12 : 10
    property real pressScale: 0.96
    radius: boxRadius
    color: Theme.bg
    border.color: Theme.border

    Spring { id: a }
    Spring { id: b }
    Spring { id: sx; stiffness: 300; damping: 20 }
    property int cur: -1
    property real segW: 0

    function place(snap) {
        const btn = rep.itemAt(index)
        if (!btn) return
        const left = btn.x, right = btn.x + btn.width
        segW = btn.width
        if (snap || cur < 0) { a.to = left; b.to = right; a.jump(left); b.jump(right); sx.to = left; sx.jump(left) }
        else if (index > cur) { b.stiffness = springs[0]; b.damping = springs[1]; a.stiffness = springs[2]; a.damping = springs[3]; a.to = left; b.to = right; sx.to = left }
        else { a.stiffness = springs[0]; a.damping = springs[1]; b.stiffness = springs[2]; b.damping = springs[3]; a.to = left; b.to = right; sx.to = left }
        cur = index
    }
    onIndexChanged: place(false)
    onWidthChanged: Qt.callLater(place, true)
    Component.onCompleted: Qt.callLater(place, true)

    Rectangle {
        id: pill
        visible: root.index >= 0
        readonly property real sp: root.squash ? Math.min(0.22, Math.abs(sx.velocity) / 1400) : 0
        x: root.pad + 1 + (root.squash ? sx.value : a.value)
        y: root.pad + 1
        width: root.squash ? root.segW : Math.max(0, b.value - a.value)
        height: root.tabHeight
        transform: Scale { origin.x: 0; origin.y: root.tabHeight / 2; xScale: 1 + pill.sp; yScale: 1 - pill.sp * 0.5 }
        radius: root.pillRadius
        color: root.outline ? Theme.tint : Theme.accent
        border.width: root.outline ? 1 : 0
        border.color: Theme.accentText
        // canvas Main:153: the mode pill has box-shadow 0 6px 18px tint (D-015)
        layer.enabled: root.tabHeight >= 36 && !root.outline && Motion.level > 0
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Theme.tint
            shadowBlur: 0.6
            blurMax: 32
            shadowVerticalOffset: 6
            autoPaddingEnabled: true
        }
    }
    Row {
        id: row
        x: root.pad + 1; y: root.pad + 1
        spacing: root.gap
        width: root.fill ? root.width - root.pad * 2 - 2 : implicitWidth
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
                scale: pressed ? root.pressScale : 1
                PressBehavior on scale {}
            }
        }
    }
}
