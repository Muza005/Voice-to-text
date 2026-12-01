import QtQuick
import VoiceToText.Core

// The recording pulse of the canvas (D-010, D-071): box-shadow 0 0 0 0 → 0 0 0 <spread>px, the red
// fading from .45 to 0, ease-out, forever. Window: 16 px in 1.4 s (#dc2626); panel: 8 px in 1.2 s
// (#ef4444). Put it in the button's background, under the button face. Off below "smooth" and with
// the system "reduce motion" (the level is capped there).
Rectangle {
    id: p
    property bool running: false
    property real spread: 16
    property int period: 1400
    property color tone: "#dc2626"
    property real t: 0
    readonly property bool active: running && Motion.level >= 2
    anchors.centerIn: parent
    width: parent.width + 2 * spread * t
    height: width
    radius: width / 2
    color: Qt.alpha(tone, 0.45 * (1 - t))
    visible: active
    NumberAnimation on t {
        running: p.active
        from: 0; to: 1
        duration: p.period
        loops: Animation.Infinite
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0, 0, 0.58, 1, 1, 1]
    }
}
