import QtQuick
import VoiceToText.Core

// File Drop of the canvas (motion kit data-ms-drop): a 296×216 zone, radius 28, with a 72 px core.
// - hovered by a dragged file: the zone lifts (2.5 %, 300/26), the core rises 5 px, the arrow bobs;
// - working: the arrow goes, a ring fills with the progress and the percent shows (420/30);
// - done: the core fills with the accent (260/21) and a tick draws itself (200/26), 2.6 s later
//   the zone goes back to idle;
// - the two lines change by rolling up (360/30): the old one leaves, the new one rises 16 px.
// phase: "idle", "work", "done"; progress 0…1.
Item {
    id: fd
    property string phase: "idle"
    property bool hot: false
    property real progress: 0
    property string title
    property string sub
    property color surface: Theme.surface2
    signal clicked()

    // ---- springs (kit names)
    Spring { id: zs; stiffness: 380; damping: 16; to: 1; value: 1 }
    Spring { id: zh; stiffness: 300; damping: 26; to: fd.phase === "idle" && fd.hot ? 1 : 0 }
    Spring { id: cs; stiffness: 420; damping: 14; to: 1; value: 1 }
    Spring { id: upS; stiffness: 420; damping: 30; to: fd.phase === "idle" ? 1 : 0; value: 1 }
    Spring { id: po; stiffness: 420; damping: 30; to: fd.phase === "work" ? 1 : 0 }
    Spring { id: ro; stiffness: 300; damping: 30; to: fd.phase === "work" ? 1 : 0 }
    Spring { id: gS; stiffness: 260; damping: 21; to: fd.phase === "done" ? 1 : 0 }
    Spring { id: kS; stiffness: 200; damping: 26; to: fd.phase === "done" ? 1 : 0 }
    onPhaseChanged: {
        if (phase === "work") { cs.jump(1.2); zs.jump(0.965) }
        else if (phase === "done") cs.jump(0.84)
    }
    property real clock: 0
    FrameAnimation { running: fd.visible && (zh.value > 0.01) && Motion.level >= 2; onTriggered: fd.clock += frameTime }

    Rectangle {
        id: zone
        anchors.centerIn: parent
        width: Math.min(296, fd.width - 32)
        height: 216
        radius: 28
        color: fd.surface
        scale: zs.value * (1 + 0.025 * zh.value)
        clip: true
        Rectangle { anchors.fill: parent; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(23 / 255, 24 / 255, 26 / 255, 0.07); opacity: Math.max(0, Math.min(1, zh.value)) }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onPressed: zs.jump(0.975); onClicked: fd.clicked() }

        // the core
        Item {
            id: core
            x: (zone.width - 72) / 2; y: 38
            width: 72; height: 72
            transform: [Translate { y: -5 * zh.value }, Scale { origin.x: 36; origin.y: 36; xScale: cs.value; yScale: cs.value }]
            Rectangle { anchors.fill: parent; radius: 36; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(23 / 255, 24 / 255, 26 / 255, 0.07) }
            Rectangle { anchors.centerIn: parent; width: 72; height: 72; radius: 36; color: Theme.accent; scale: Math.max(0, gS.value) }
            // the ring: a track and the progress arc (r 33, 3 px, round ends, from the top)
            Canvas {
                anchors.fill: parent
                opacity: Math.max(0, Math.min(1, ro.value))
                property real p: fd.progress
                property bool dk: Theme.dark
                onPChanged: requestPaint()
                onDkChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d"); g.reset()
                    g.lineWidth = 3; g.lineCap = "round"
                    g.strokeStyle = Theme.dark ? "rgba(255,255,255,0.14)" : "rgba(23,24,26,0.12)"
                    g.beginPath(); g.arc(36, 36, 33, 0, Math.PI * 2); g.stroke()
                    if (p > 0) {
                        g.strokeStyle = Theme.dark ? "#ffffff" : "#0e0f11"
                        g.beginPath(); g.arc(36, 36, 33, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.min(1, p)); g.stroke()
                    }
                }
            }
            // the arrow, bobbing while a file is over the zone
            Canvas {
                id: arrowC
                anchors.centerIn: parent
                width: 26; height: 26
                readonly property real bob: -3.5 * Math.max(0, Math.min(1, zh.value)) * (0.5 + 0.5 * Math.sin(fd.clock * 7))
                opacity: Math.max(0, Math.min(1, upS.value))
                transform: [Translate { y: arrowC.bob + (1 - upS.value) * -12 }, Scale { origin.x: 13; origin.y: 13; xScale: 0.6 + 0.4 * upS.value; yScale: 0.6 + 0.4 * upS.value }]
                property color c: Theme.text
                onCChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d"); g.reset(); g.scale(26 / 24, 26 / 24)
                    g.strokeStyle = c; g.lineWidth = 2; g.lineCap = "round"; g.lineJoin = "round"
                    g.beginPath(); g.moveTo(12, 19); g.lineTo(12, 5); g.moveTo(5.5, 11.5); g.lineTo(12, 5); g.lineTo(18.5, 11.5); g.stroke()
                }
            }
            Text {
                anchors.centerIn: parent
                text: Math.round(fd.progress * 100)
                color: Theme.text
                font.pixelSize: 19; font.weight: Font.DemiBold; font.letterSpacing: -0.4; font.features: { "tnum": 1 }
                opacity: Math.max(0, Math.min(1, po.value))
                scale: 0.7 + 0.3 * po.value
            }
            DrawCheck {
                anchors.centerIn: parent
                width: 30; height: 30
                color: "white"
                lineWidth: 2.4
                opacity: Math.max(0, Math.min(1, kS.value * 4))
                progress: Math.max(0, Math.min(1, kS.value))
            }
        }

        // the two lines
        RollLine { y: 130; width: zone.width - 32; x: 16; height: 24; text: fd.title; pixelSize: 16; weight: Font.DemiBold; color: Theme.text }
        RollLine { y: 157; width: zone.width - 32; x: 16; height: 20; text: fd.sub; pixelSize: 13; weight: Font.Normal; color: Theme.muted }
    }

    component RollLine: Item {
        id: rl
        property string text
        property int pixelSize
        property int weight
        property color color
        clip: true
        property bool front: false
        Spring { id: oS; stiffness: 360; damping: 30; to: 1; value: 1 }
        onTextChanged: {
            if (!a.text && !b.text) { a.text = text; return }
            if ((front ? b : a).text === text) return
            front = !front
            ;(front ? b : a).text = text
            oS.jump(0); oS.to = 1
        }
        Component.onCompleted: a.text = text
        Text {
            id: a
            width: rl.width; height: rl.height
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            color: rl.color; font.pixelSize: rl.pixelSize; font.weight: rl.weight; font.features: { "tnum": 1 }
            readonly property real o: Math.max(0, Math.min(1, oS.value))
            opacity: !rl.front ? Math.max(0, Math.min(1, (o - 0.35) / 0.65)) : Math.max(0, Math.min(1, 1 - o * 1.8))
            y: !rl.front ? (1 - oS.value) * 16 : -oS.value * 16
        }
        Text {
            id: b
            width: rl.width; height: rl.height
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            color: rl.color; font.pixelSize: rl.pixelSize; font.weight: rl.weight; font.features: { "tnum": 1 }
            readonly property real o: Math.max(0, Math.min(1, oS.value))
            opacity: rl.front ? Math.max(0, Math.min(1, (o - 0.35) / 0.65)) : Math.max(0, Math.min(1, 1 - o * 1.8))
            y: rl.front ? (1 - oS.value) * 16 : -oS.value * 16
        }
    }
}
