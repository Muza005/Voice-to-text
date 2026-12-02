import QtQuick
import QtQuick.Effects
import QtQuick.Controls.Basic
import VoiceToText.Core

// Hold Button of the canvas (motion kit data-ms-hold), press and hold 1.2 s, no dialog (SPEC 6):
// - pressed, the button shrinks to 0.96 (520/20) and fills from the left at a steady pace;
//   the part under the fill shows the label in the "on" colour;
// - let go early: the fill runs back (260/14) and the button shakes (700/9), harder the further it got;
// - held through: it folds into a circle (320/20), turns the accent colour, the label blurs away
//   and a tick draws itself; 0.62 s later the action runs, at 1.7 s the button comes back (256/20).
AbstractButton {
    id: hb
    property string label
    property string iconName
    property color fillColor: "#dc2626"
    property color onColor: "white"
    property color tone: Theme.text
    property color bg: "transparent"
    property color borderColor: Theme.border
    property int holdMs: 1200
    signal activated()
    // B-008: what to do with it, shown on hover and right after a press that was too short
    property string holdHint: qsTr("Press and hold")
    property bool hintShown: false
    Timer { id: hintT; interval: 1800; onTriggered: hb.hintShown = false }
    ToolTip.visible: hb.holdHint.length > 0 && hb.mode === "idle" && (hb.hintShown || hb.hovered)
    ToolTip.delay: hb.hintShown ? 0 : 700
    ToolTip.text: hb.holdHint

    implicitHeight: 40
    // The full width (canvas: a fixed width per button); layouts follow the width spring.
    property real fullWidth: row.implicitWidth + 40
    implicitWidth: wS.value
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: label + ". " + holdHint

    property string mode: "idle"       // idle, holding, done
    property real p: 0                  // fill 0…1
    Spring { id: pS; stiffness: 260; damping: 14; to: 0 }
    Spring { id: wS; stiffness: 320; damping: 20; to: hb.mode === "done" ? hb.height : hb.fullWidth }
    Spring { id: scS; stiffness: 520; damping: 20; to: hb.mode === "holding" ? 0.96 : 1; value: 1 }
    Spring { id: shake; stiffness: 700; damping: 9; to: 0 }
    readonly property real fill: mode === "holding" ? p : Math.max(0, pS.value)

    scale: scS.value
    transform: Translate { x: shake.value }

    FrameAnimation {
        running: hb.mode === "holding"
        onTriggered: {
            hb.p = Math.min(1, hb.p + frameTime * 1000 / hb.holdMs)
            if (hb.p >= 1) hb.complete()
        }
    }
    function start() {
        if (mode !== "idle" || !enabled) return
        p = Math.max(0, pS.value)
        mode = "holding"
    }
    function stop() {
        if (mode !== "holding") return
        mode = "idle"
        if (p < 1) {
            pS.stiffness = 260; pS.damping = 14
            pS.jump(p); pS.to = 0
            shake.kick(shake.velocity + 260 * Math.min(1, p * 2 + 0.3))
            if (p < 0.5) { hintShown = true; hintT.restart() }
        }
    }
    function complete() {
        mode = "done"
        pS.jump(0); p = 0
        wS.stiffness = 320; wS.damping = 20
        scS.kick(2.5)
        doneAt.restart()
        backAt.restart()
    }
    Timer { id: doneAt; interval: 620; onTriggered: hb.activated() }
    Timer { id: backAt; interval: 1700; onTriggered: { wS.stiffness = 256; wS.damping = 20; hb.mode = "idle" } }

    onPressed: start()
    onReleased: stop()
    onCanceled: stop()
    Keys.onPressed: (e) => { if ((e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !e.isAutoRepeat) { e.accepted = true; start() } }
    Keys.onReleased: (e) => { if (e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { e.accepted = true; stop() } }

    background: Rectangle {
        radius: height / 2
        color: hb.mode === "done" ? Theme.accent : hb.bg
        border.color: hb.mode === "done" ? Theme.accent : hb.borderColor
        border.width: 1
        // the fill: a rounded strip growing from the left, cut to the button's own rounded shape
        // (canvas: border-radius inherit inside overflow hidden), so it never shows past the edge
        Rectangle { id: holdMask; anchors.fill: parent; radius: parent.radius; visible: false; layer.enabled: true }
        Item {
            anchors.fill: parent
            visible: hb.mode !== "done" && hb.fill > 0.002
            layer.enabled: visible
            layer.effect: MultiEffect { maskEnabled: true; maskSource: holdMask; autoPaddingEnabled: false }
            Rectangle {
                width: Math.max(parent.height, parent.width * hb.fill)
                x: Math.min(0, parent.width * hb.fill - parent.height)
                height: parent.height
                radius: height / 2
                color: hb.fillColor
            }
        }
    }
    contentItem: Item {
        clip: true
        // the label, and over the filled part the same label in the "on" colour
        Item {
            anchors.fill: parent
            opacity: hb.mode === "done" ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 200 } }
            Row {
                id: row
                anchors.centerIn: parent
                spacing: 8
                Icon { name: hb.iconName; size: 16; color: hb.tone; visible: hb.iconName.length > 0; anchors.verticalCenter: parent.verticalCenter }
                Text { text: hb.label; color: hb.tone; font.pixelSize: 14; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
            }
            Item {
                width: parent.width * hb.fill
                height: parent.height
                clip: true
                Row {
                    x: row.x; y: row.y
                    spacing: 8
                    Icon { name: hb.iconName; size: 16; color: hb.onColor; visible: hb.iconName.length > 0; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: hb.label; color: hb.onColor; font.pixelSize: 14; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                }
            }
        }
        // the tick: appears at 0.12 s, draws in 0.45 s from 0.16 s (cubic-bezier .65 0 .35 1)
        DrawCheck {
            id: tick
            anchors.centerIn: parent
            width: 22; height: 22
            color: "white"
            lineWidth: 2.6
            opacity: 0
            progress: 0
            states: State {
                when: hb.mode === "done"
                PropertyChanges { tick.opacity: 1; tick.progress: 1 }
            }
            transitions: [
                Transition {
                    to: "*"; from: ""
                    SequentialAnimation {
                        PauseAnimation { duration: 120 }
                        NumberAnimation { target: tick; property: "opacity"; duration: 100 }
                    }
                    SequentialAnimation {
                        PauseAnimation { duration: 160 }
                        NumberAnimation { target: tick; property: "progress"; duration: 450; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.65, 0, 0.35, 1, 1, 1] }
                    }
                }
            ]
        }
    }
}
