import QtQuick
import VoiceToText.Core

// Toasts of the canvas, bottom right (motion kit data-ms-toast and the Kokonut Notification Stack):
// - a card comes in from 16 px lower at 0.96 in 0.3 s (cubic-bezier .23 1 .32 1);
// - several fold into a stack: the newest in front, two behind peek out 10 px each and shrink by
//   0.05 a step; the pointer over the stack fans it out with 8 px gaps;
// - drag a card sideways: past 100 px or flung (0.11 px/ms) it flies off (from 1400 px/s, +4200 px/s²),
//   otherwise it springs back (critically damped 520); it fades 1 − |x|/240 while dragged;
// - "info" cards leave by themselves after 2.6 s, problems stay longer.
Item {
    id: ts
    // one card is as wide as its words, up to 560 (Main:327); a stack is 380 (Brand:112) (D-029)
    width: rep.count === 1 && rep.itemAt(0) ? Math.max(200, Math.min(560, rep.itemAt(0).natural)) : 380
    height: stack.height
    anchors.right: parent ? parent.right : undefined
    anchors.bottom: parent ? parent.bottom : undefined
    anchors.margins: 28
    z: 40

    // show(text, dot, action, onAction, ms)
    function show(text, dot, action, onAction, ms) {
        model.insert(0, { key: nextKey++, text: text, dot: String(dot || Theme.accentText), action: action || "",
                          ttl: ms || 2600 })
        if (onAction) actions[nextKey - 1] = onAction
    }
    property int nextKey: 0
    property var actions: ({})
    ListModel { id: model }
    function drop(key) {
        for (let i = 0; i < model.count; ++i) if (model.get(i).key === key) { model.remove(i); return }
    }

    HoverHandler { id: hover }
    readonly property bool fanned: hover.hovered && model.count > 1
    readonly property int peek: 10
    readonly property int gap: 8

    Item {
        id: stack
        width: parent.width
        // collapsed: the front card plus a strip for each of up to two behind; fanned: all of them
        readonly property real frontH: rep.count ? (rep.itemAt(0) ? rep.itemAt(0).h : 52) : 0
        height: {
            if (!rep.count) return 0
            if (ts.fanned) { let h = 0; for (let i = 0; i < rep.count; ++i) h += (rep.itemAt(i) ? rep.itemAt(i).h : 52) + (i ? ts.gap : 0); return h }
            return frontH + Math.min(rep.count - 1, 2) * ts.peek
        }
        Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] } }
        Repeater {
            id: rep
            model: model
            Item {
                id: card
                required property int index
                required property int key
                required property string text
                required property string dot
                required property string action
                required property int ttl
                readonly property real h: face.implicitHeight
                readonly property real natural: 16 + 8 + 12 + msg.implicitWidth + (actLink.visible ? actLink.implicitWidth + 12 : 0) + 16
                width: stack.width
                height: h
                z: 100 - index
                // place in the stack (bottom aligned: each one behind shows a strip under the front)
                readonly property real offsetFanned: { let y = 0; for (let i = 0; i < index; ++i) y += (rep.itemAt(i) ? rep.itemAt(i).h : 52) + ts.gap; return y }
                readonly property real sc: ts.fanned ? 1 : 1 - index * 0.05
                readonly property real ty: ts.fanned ? offsetFanned : stack.frontH + index * ts.peek - h * sc
                readonly property bool hidden: !(ts.fanned || index <= 2)
                y: ty
                Behavior on y { NumberAnimation { duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] } }
                transformOrigin: Item.Top
                scale: sc
                Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] } }
                opacity: hidden ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 300 } }
                Timer { running: !hover.hovered && !drag.active && card.index === 0; interval: card.ttl; onTriggered: ts.drop(card.key) }

                Rectangle {
                    id: face
                    width: parent.width
                    implicitHeight: row.implicitHeight + 24
                    radius: 14
                    color: Theme.dark ? "#20242c" : "#18181b"
                    border.color: Theme.dark ? "#3a404b" : "#18181b"
                    property real sx: 0
                    x: sx
                    // kit:552: the card fades in with the rise (D-028)
                    opacity: enter * (fly.running ? Math.max(0, 1 - Math.abs(sx) / (width * 1.1)) : sx === 0 ? 1 : Math.max(1 - Math.abs(sx) / 240, 0.3))
                    // the entrance
                    property real enter: 0
                    NumberAnimation on enter { running: true; from: 0; to: 1; duration: Motion.level === 0 ? 0 : 300; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] }
                    transform: [Translate { y: (1 - face.enter) * 16 }, Scale { origin.x: face.width / 2; origin.y: face.height / 2; xScale: 0.96 + 0.04 * face.enter; yScale: 0.96 + 0.04 * face.enter }]
                    Row {
                        id: row
                        x: 16; y: 12
                        width: parent.width - 30
                        spacing: 12
                        Rectangle { width: 8; height: 8; radius: 4; color: card.dot; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            id: msg
                            width: parent.width - 20 - (actLink.visible ? actLink.width + 12 : 0)
                            text: card.text
                            color: "#eceef2"
                            font.pixelSize: 14; font.weight: Font.Medium
                            wrapMode: Text.Wrap
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            id: actLink
                            visible: card.action.length > 0
                            text: card.action
                            color: "#eceef2"
                            font.pixelSize: 14; font.weight: Font.DemiBold; font.underline: true
                            anchors.verticalCenter: parent.verticalCenter
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { const a = ts.actions[card.key]; if (a) a(); ts.drop(card.key) }
                            }
                        }
                    }
                    // swipe to dismiss
                    DragHandler {
                        id: drag
                        target: null
                        xAxis.enabled: true; yAxis.enabled: false
                        property real startX: 0
                        property var samples: []
                        onActiveChanged: {
                            if (active) { snap.stop(); fly.stop(); startX = face.sx; samples = [] }
                            else {
                                const sm = samples.filter(q => Date.now() - q.t < 80)
                                const vel = sm.length > 1 ? (sm[sm.length - 1].x - sm[0].x) / Math.max(1, sm[sm.length - 1].t - sm[0].t) : 0
                                const dir = Math.abs(face.sx) > 100 ? Math.sign(face.sx) : Math.abs(vel) > 0.11 ? Math.sign(vel) : 0
                                if (dir) { fly.dir = dir; fly.sp = Math.max(Math.abs(vel) * 1000, 1400); fly.start() }
                                else { snap.v = vel * 1000; snap.start() }
                            }
                        }
                        onTranslationChanged: {
                            face.sx = startX + translation.x
                            samples.push({ t: Date.now(), x: face.sx })
                        }
                    }
                    FrameAnimation {
                        id: fly
                        property real dir: 1
                        property real sp: 1400
                        onTriggered: {
                            const dt = Math.min(frameTime, 1 / 30)
                            sp += 4200 * dt
                            face.sx += dir * sp * dt
                            if (Math.abs(face.sx) > face.width * 1.1) { stop(); ts.drop(card.key) }
                        }
                    }
                    FrameAnimation {
                        id: snap
                        property real v: 0
                        onTriggered: {
                            const dt = Math.min(frameTime, 1 / 30), k = 520, c = 2 * Math.sqrt(k)
                            v += (-k * face.sx - c * v) * dt
                            const nx = face.sx + v * dt
                            if (Math.abs(nx) < 0.5 && Math.abs(v) < 5) { face.sx = 0; stop(); return }
                            face.sx = nx
                        }
                    }
                }
            }
        }
    }
}
