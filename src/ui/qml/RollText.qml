import QtQuick
import QtQuick.Effects
import VoiceToText.Core

// Rolling value of the canvas (motion kit data-ms-num, kit:1068-1088, D-014): a new value rolls in
// over the old one by its full height on a 420/32 spring; numbers that grow come from below, the
// others from above; the incoming one is blurred up to 2 px while it moves.
Item {
    id: r
    property string text: ""
    property color color: Theme.text
    property int pixelSize: 14
    property int weight: Font.Normal
    property int horizontalAlignment: Text.AlignLeft
    property bool tabular: true
    property int elide: Text.ElideNone

    implicitHeight: Math.max(a.implicitHeight, b.implicitHeight)
    implicitWidth: (front ? b : a).implicitWidth
    clip: true

    Spring { id: pS; stiffness: 420; damping: 32; to: 0 }
    property int front: 0          // 0: a is the current value
    property real dir: 1
    property bool first: true
    onTextChanged: {
        if (first) { a.text = text; first = false; return }
        const cur = front ? b : a
        if (cur.text === text) return
        const nv = parseFloat(text), ov = parseFloat(cur.text)
        dir = nv >= ov ? 1 : -1      // NaN for words: they roll down, as in the kit
        front = front ^ 1
        ;(front ? b : a).text = text
        pS.jump(1); pS.to = 0
    }
    Component.onCompleted: if (first) { a.text = text; first = false }

    readonly property real p: Math.max(0, Math.min(1, pS.value))
    component Slot: Text {
        property bool isCur
        width: r.width
        height: r.height
        color: r.color
        font.pixelSize: r.pixelSize
        font.weight: r.weight
        font.features: r.tabular ? { "tnum": 1 } : {}
        horizontalAlignment: r.horizontalAlignment
        verticalAlignment: Text.AlignVCenter
        elide: r.elide
        y: isCur ? r.p * r.height * r.dir : (r.p - 1) * r.height * r.dir
        opacity: isCur ? 1 - r.p : r.p
        visible: opacity > 0.002
        layer.enabled: isCur && r.p > 0.01 && Motion.level >= 2
        layer.effect: MultiEffect { blurEnabled: true; blurMax: 4; blur: r.p * 0.5; autoPaddingEnabled: true }
    }
    Slot { id: a; isCur: r.front === 0 }
    Slot { id: b; isCur: r.front === 1 }
}
