import QtQuick
import VoiceToText.Core

// Jelly Slider of the canvas (motion kit data-ms-jelly), line for line:
// - the thumb (28 px) follows on a 900/50 spring while dragged, settles on 300/14 when let go
//   (a little overshoot), 420/34 when the value comes from outside; past the ends it rubber-bands;
// - it stretches with its speed (up to 1.4×) and grows 1.08 on hover, 1.16 while dragged (520/16);
// - a drop (36 px) chases the thumb on 260/18 and tilts with the lag; dragged or focused it rises
//   38 px and shows the value; the two are drawn gooey (blur + threshold), so they pull apart;
// - marks under the rail light up to the value, numbers under the majors.
Item {
    id: js
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property real markStep: stepSize
    property var majors: []
    property var nums: []
    property string suffix: ""
    property real value: from
    signal moved(real value)          // live, while dragging
    signal released(real value)       // the final value

    implicitHeight: 32 + 8 + 8 + (nums.length ? 20 : 0)
    implicitWidth: 220
    opacity: enabled ? 1 : 0.4
    Accessible.role: Accessible.Slider
    activeFocusOnTab: true

    readonly property color inverse: Theme.dark ? "#ffffff" : "#0e0f11"
    readonly property color onInverse: Theme.dark ? "#000000" : "#f4f3f1"
    readonly property color fill3: Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(23 / 255, 24 / 255, 26 / 255, 0.12)
    readonly property color text2: Theme.dark ? Qt.rgba(1, 1, 1, 0.78) : "#3c3b37"

    readonly property real r: 12          // thumb hit radius
    readonly property real tr: 14         // thumb radius
    readonly property real d: 18          // drop radius
    readonly property real cy: 16
    readonly property real rise: -38
    readonly property real rest: 0.5
    readonly property real wd: width
    readonly property real span: Math.max(wd - 2 * r, 1)
    function frac(v) { return (v - from) / (to - from) }
    function toX(v) { return r + frac(v) * span }
    function toV(x) { return from + Math.max(0, Math.min(1, (x - r) / span)) * (to - from) }
    function snapV(v) { return Math.max(from, Math.min(to, Math.round((v - from) / stepSize) * stepSize + from)) }
    function rubber(x, mn, mx) {
        const dd = 18
        if (x < mn) return mn - (1 - 1 / ((mn - x) * 0.55 / dd + 1)) * dd
        if (x > mx) return mx + (1 - 1 / ((x - mx) * 0.55 / dd + 1)) * dd
        return x
    }

    property bool dragging: false
    property bool lifted: false        // focused from the keyboard: the drop stays up
    readonly property bool up: dragging || lifted

    Spring { id: thumbX; stiffness: 900; damping: 50 }
    Spring { id: dropX; stiffness: 260; damping: 18; to: thumbX.value }
    Spring { id: dropY; stiffness: 420; damping: 22; to: js.up ? js.cy + js.rise : js.cy }
    Spring { id: dropS; stiffness: 420; damping: 22; to: js.up ? 1 : js.rest }
    Spring { id: press; stiffness: 520; damping: 16; to: js.dragging ? 1.16 : rail.containsMouse ? 1.08 : 1 }

    property bool placed: false
    function place() {
        if (width <= 2 * r) return
        const x = toX(value)
        if (!placed) { thumbX.to = x; thumbX.jump(x); dropX.jump(x); placed = true; return }
        if (dragging) return
        if (Math.abs(snapV(toV(thumbX.to)) - value) > 1e-6) { thumbX.stiffness = 420; thumbX.damping = 34; thumbX.to = x }
    }
    onValueChanged: place()
    onWidthChanged: { if (placed) { const x = toX(value); thumbX.to = x; thumbX.jump(x); dropX.jump(x) } else place() }
    Component.onCompleted: place()

    readonly property real shownValue: snapV(toV(thumbX.value))
    Accessible.name: shownValue + suffix

    // ---------------------------------------------------------------- the rail
    MouseArea {
        id: rail
        width: parent.width
        height: 32
        hoverEnabled: true
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        preventStealing: true
        onPressed: (m) => {
            js.forceActiveFocus(Qt.MouseFocusReason)
            js.dragging = true
            thumbX.stiffness = 900; thumbX.damping = 50
            thumbX.to = js.rubber(m.x, js.r, js.wd - js.r)
            js.moved(js.snapV(js.toV(thumbX.to)))
        }
        onPositionChanged: (m) => {
            if (!js.dragging) return
            thumbX.to = js.rubber(m.x, js.r, js.wd - js.r)
            js.moved(js.snapV(js.toV(thumbX.to)))
        }
        function end() {
            if (!js.dragging) return
            js.dragging = false
            thumbX.stiffness = 300; thumbX.damping = 14
            const v = js.snapV(js.toV(Math.max(js.r, Math.min(js.wd - js.r, thumbX.to))))
            thumbX.to = js.toX(v)
            js.moved(v)
            js.released(v)
        }
        onReleased: end()
        onCanceled: end()

        // track and fill
        Rectangle {
            x: 0; y: 13; width: parent.width; height: 6; radius: 3
            color: js.fill3
            clip: true
            Rectangle {
                height: 6; radius: 3
                color: js.inverse
                width: Math.max(0, Math.min(thumbX.value, js.wd)) * Math.max(0, Math.min(1, (thumbX.value - js.r) / js.r))
            }
        }

        // the gooey pair: the drop and the thumb melt together when close (canvas: blur σ 8 + alpha cut)
        Goo {
            x: -40; y: -80
            width: parent.width + 80; height: 140
            color: js.inverse
            readonly property real st: 1 + Math.min(Math.abs(thumbX.velocity) / 2400, 0.4)
            thumbX: thumbX.value + 40
            thumbY: js.cy + 80
            thumbR: js.tr
            thumbSx: st * press.value
            thumbSy: press.value / st
            dropX: dropX.value + 40
            dropY: dropY.value + 80
            dropR: js.d * dropS.value
        }
        // the value in the drop
        Text {
            readonly property real o: Math.max(0, Math.min(1, (dropS.value - 0.7) / 0.25))
            width: 36; height: 36
            x: dropX.value - js.d
            y: dropY.value - js.d
            rotation: Math.max(-28, Math.min(28, (dropX.value - thumbX.value) * 0.9))
            scale: dropS.value
            opacity: o
            visible: o > 0
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            text: js.shownValue + js.suffix
            color: js.onInverse
            font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: -0.2
            font.features: { "tnum": 1 }
        }
    }

    // ---------------------------------------------------------------- marks and numbers
    Item {
        id: marks
        y: 32 + 8
        width: parent.width
        height: 8
        Repeater {
            model: Math.floor((js.to - js.from) / js.markStep + 1e-6) + 1
            Rectangle {
                required property int index
                readonly property real v: js.from + index * js.markStep
                readonly property bool major: js.majors.indexOf(v) >= 0
                readonly property bool on: v <= js.shownValue
                x: 12 + (marks.width - 24) * js.frac(v) - 0.75
                width: 1.5
                height: major ? 8 : 4
                radius: 1
                color: on ? (major ? Theme.text : js.text2) : (major ? Theme.muted : js.fill3)
                Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 200 } }
            }
        }
    }
    Item {
        visible: js.nums.length > 0
        y: marks.y + 8 + 6
        width: parent.width
        height: 14
        Repeater {
            model: js.nums
            Text {
                required property var modelData
                x: 12 + (parent.width - 24) * js.frac(modelData) - width / 2
                text: modelData
                color: modelData <= js.shownValue ? js.text2 : Theme.muted
                font.pixelSize: 11; font.weight: Font.Medium
                font.features: { "tnum": 1 }
            }
        }
    }

    // Development screenshots only: hold the thumb and pull it to 3/4 of the rail.
    function devDrag() { dragging = true; thumbX.stiffness = 900; thumbX.damping = 50; thumbX.to = r + 0.75 * span }

    Keys.onPressed: (e) => {
        const step = { [Qt.Key_Right]: stepSize, [Qt.Key_Up]: stepSize, [Qt.Key_Left]: -stepSize, [Qt.Key_Down]: -stepSize,
                       [Qt.Key_PageUp]: stepSize * 2, [Qt.Key_PageDown]: -stepSize * 2 }[e.key]
        const abs = e.key === Qt.Key_Home ? from : e.key === Qt.Key_End ? to : undefined
        if (step === undefined && abs === undefined) return
        e.accepted = true
        const next = abs !== undefined ? abs : snapV(snapV(toV(thumbX.to)) + step)
        thumbX.stiffness = 420; thumbX.damping = 34; thumbX.to = toX(next)
        lifted = true
        moved(next); released(next)
    }
    onActiveFocusChanged: lifted = activeFocus && !dragging && !rail.pressed && !rail.containsMouse
}
