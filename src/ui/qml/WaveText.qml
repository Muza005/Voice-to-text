import QtQuick
import QtQuick.Effects
import VoiceToText.Core

// Thinking text of the canvas (motion kit data-ms-wave, Kokonut AI Text Loading) on the run button:
// - a new text comes in letter by letter (18 ms apart, 0.28 s, rising 8 px, cubic-bezier .23 1 .32 1);
//   the old one leaves upward in 0.15 s;
// - while "on" (the request is running) the letters pulse to 0.3 one after another
//   (1.6 s ease-in-out, 0.07 s apart).
Item {
    id: wt
    property string text
    property bool on: false
    property color color: "white"
    property int pixelSize: 16
    property int weight: Font.DemiBold

    implicitWidth: cur.implicitWidth
    implicitHeight: cur.implicitHeight
    property bool first: true

    onTextChanged: {
        if (first) return
        old.word = cur.word
        old.leave()
        cur.fresh = true     // the new letters come in
        cur.word = text
    }
    Component.onCompleted: { cur.fresh = false; cur.word = text; first = false }

    component Word: Row {
        id: w
        property string word
        property bool fresh: true
        property bool leaving: false
        function leave() { leaving = true; outAnim.restart() }
        opacity: 1
        NumberAnimation on opacity { id: outAnim; running: false; from: 1; to: 0; duration: 150; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] }
        transform: Translate { id: wy; y: w.leaving ? -6 * (1 - w.opacity) : 0 }
        Repeater {
            model: w.word.split("")     // a new array: the letters are made again
            Text {
                id: letter
                required property int index
                required property string modelData
                text: modelData
                color: wt.color
                font.pixelSize: wt.pixelSize
                font.weight: wt.weight
                // entrance: decided once, when the letter is made. A binding here would drop the
                // letters to 0 when Motion.level comes back from 0 (the window was hidden or in the
                // tray), with no animation left to bring them in: the button stayed empty (B-001).
                property real enter: 1
                property real pulse: 1
                Connections {
                    target: Motion
                    function onLevelChanged() { if (Motion.level === 0) { inAnim.stop(); letter.enter = 1 } }
                }
                opacity: enter * pulse
                transform: Translate { y: (1 - letter.enter) * 8 }
                // blur(4px) → 0 while it comes in
                layer.enabled: enter < 0.999 && Motion.level >= 2
                layer.effect: MultiEffect { blurEnabled: true; blurMax: 8; blur: Math.max(0, 1 - letter.enter) * 0.5 }
                Component.onCompleted: if (w.fresh && !w.leaving && Motion.level > 0) { enter = 0; inAnim.start() }
                SequentialAnimation {
                    id: inAnim
                    PauseAnimation { duration: letter.index * 18 }
                    NumberAnimation { target: letter; property: "enter"; to: 1; duration: 280; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] }
                }
                // the thinking wave
                SequentialAnimation on pulse {
                    running: wt.on && !w.leaving && Motion.level >= 2
                    loops: Animation.Infinite
                    PauseAnimation { duration: letter.index * 70 }
                    SequentialAnimation {
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.3; duration: 800; easing.type: Easing.InOutQuad }
                        NumberAnimation { to: 1; duration: 800; easing.type: Easing.InOutQuad }
                    }
                    onRunningChanged: if (!running) letter.pulse = 1
                }
            }
        }
    }

    Word { id: old; visible: leaving && opacity > 0 }
    Word { id: cur }
}
