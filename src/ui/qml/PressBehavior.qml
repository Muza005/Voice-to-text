import QtQuick
import VoiceToText.Core

// The press of every canvas button (D-001): button:active { transform: scale(.96) } with
// transition transform .16s cubic-bezier(.3,1.6,.5,1). Use: scale: pressed ? 0.96 : 1; PressBehavior on scale {}
Behavior {
    enabled: Motion.level > 0
    NumberAnimation { duration: 160; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 1.6, 0.5, 1, 1, 1] }
}
