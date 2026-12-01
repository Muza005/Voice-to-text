import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Layouts
import VoiceToText.Core

// Springy Input of the canvas (motion kit data-ms-springy) for the OpenAI key:
// - a 60 px pill; the label floats up and shrinks when focused or filled (420/26);
// - every typed character drops in (0.5 s, from below, turned and small, with a bounce), removed
//   ones fly up and away (0.34 s); the key is shown as dots except its last four characters;
// - the caret runs on a 700/32 spring and stretches with its speed, blinks once still;
// - a wrong shape: the characters shake one after another, the rim turns orange, the field shakes
//   (700/10) and the line under it says why;
// - a right one: the characters fly up, the key is saved and checked; once OpenAI says it works
//   the field turns the accent colour and shrinks to a 300 px pill with a drawn tick and
//   "Key works, …last4", then comes back.
ColumnLayout {
    id: kf
    spacing: 10
    property string error: ""
    readonly property var pattern: /^sk-[A-Za-z0-9_\-]{20,}$/
    readonly property color orange: "#ff9f0a"
    readonly property color inverse: Theme.dark ? "#ffffff" : "#0e0f11"
    readonly property color onInverse: Theme.dark ? "#000000" : "#f4f3f1"
    property bool busy: false
    property bool bad: false          // OpenAI turned the key down
    property bool ok: false
    property string okText: ""

    // Development screenshots only: type a key letter by letter, then submit a wrong one.
    function devType() { input.forceActiveFocus(); devT.n = 0; devT.start() }
    Timer { id: devT; property int n: 0; interval: 45; repeat: true
        onTriggered: { const k = "sk-proj-Ab12Cd34Ef56Gh"; if (n >= k.length) { stop(); return } input.insert(input.cursorPosition, k[n]); n++ } }
    function devBad() { input.text = input.text.slice(0, 10); submit() }

    function submit() {
        if (busy) return
        const k = input.text.trim()
        if (!pattern.test(k)) {
            for (let i = 0; i < chars.count; ++i) chars.itemAt(i).nope(i * 14)
            error = k ? qsTr("A key starts with sk- and is longer; check that it was pasted whole") : qsTr("Paste the key first")
            shake.kick(shake.velocity + 420)
            input.forceActiveFocus()
            return
        }
        busy = true
        error = ""
        for (let i = 0; i < chars.count; ++i) chars.itemAt(i).fly(i * 16)
        pending = k
        Secrets.save(k)
        KeyCheck.check(k)
        flyDone.interval = 250 + chars.count * 16
        flyDone.restart()
    }
    property string pending: ""
    Timer { id: flyDone; onTriggered: { kf.prev = ""; charModel.clear(); input.text = "" } }
    Connections {
        target: KeyCheck
        function onStateChanged() {
            if (!kf.busy) return
            if (KeyCheck.state === KeyCheck.Valid) {
                kf.okText = qsTr("Key works, …%1").arg(kf.pending.slice(-4))
                kf.ok = true
                widthS.jump(field.width); widthS.stiffness = 300; widthS.damping = 20; widthS.to = 300
                backAt.restart()
            } else if (KeyCheck.state !== KeyCheck.Checking) {
                // the reason is in the status line under the field (Settings page)
                kf.busy = false
                kf.bad = true
                shake.kick(shake.velocity + 420)
            }
        }
    }
    Timer {
        id: backAt
        interval: 2800
        onTriggered: { kf.ok = false; widthS.stiffness = 240; widthS.damping = 20; widthS.to = kf.width; release.restart() }
    }
    Timer { id: release; interval: 600; onTriggered: { kf.busy = false; widthS.jump(0) } }

    // ---- springs
    Spring { id: caretS; stiffness: 700; damping: 32 }
    Spring { id: labelS; stiffness: 420; damping: 26; to: input.activeFocus || input.text.length > 0 ? 1 : 0 }
    Spring { id: widthS; stiffness: 300; damping: 20 }
    Spring { id: shake; stiffness: 700; damping: 10; to: 0 }

    // ---- the characters (a ListModel: each keeps its own animation; deleted ones fly off)
    ListModel { id: charModel }
    property string prev: ""
    function syncChars() {
        const next = input.text
        if (next === prev) return
        let a = 0
        while (a < prev.length && a < next.length && prev[a] === next[a]) a++
        let b = 0
        while (b < prev.length - a && b < next.length - a && prev[prev.length - 1 - b] === next[next.length - 1 - b]) b++
        const gone = prev.length - a - b
        for (let i = a; i < a + gone; ++i) {
            const it = chars.itemAt(i)
            if (it) ghosts.leave(it.text, it.x)
        }
        if (gone > 0) charModel.remove(a, gone)
        for (let i = a; i < next.length - b; ++i) charModel.insert(i, { delay: Math.min(i - a, 30) * 18, fresh: true })
        prev = next
        lastMove = Date.now()
        error = ""
        bad = false
        if (!busy) KeyCheck.reset()
    }
    property double lastMove: 0
    function glyph(i) {
        const t = input.text
        return i < t.length - 4 ? "•" : t[i] === " " ? " " : t[i]
    }

    Rectangle {
        id: field
        Layout.fillWidth: !kf.ok && widthS.value < 1
        Layout.preferredWidth: widthS.value > 1 ? widthS.value : -1
        Layout.maximumWidth: 560
        implicitHeight: 60
        radius: 30
        color: kf.ok ? Theme.accent : Theme.bg
        Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 300 } }
        border.width: kf.error || kf.bad || input.activeFocus ? 1.5 : 1
        border.color: kf.error || kf.bad ? kf.orange : input.activeFocus ? Theme.accentText : Theme.border
        transform: Translate { x: shake.value }
        clip: true

        // floating label
        Text {
            x: 22; y: 20
            text: Secrets.hasKey ? qsTr("Paste a new key sk-… to replace …%1").arg(Secrets.lastFour) : qsTr("Paste the key sk-…")
            color: Theme.muted
            font.pixelSize: 16
            transformOrigin: Item.TopLeft
            transform: [Scale { xScale: 1 - 0.3 * labelS.value; yScale: 1 - 0.3 * labelS.value }, Translate { y: -13 * labelS.value }]
            opacity: kf.ok ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 200 } }
        }

        // the text box
        Item {
            id: box
            x: 22; y: 27
            width: field.width - 22 - 62
            height: 24
            clip: true
            opacity: kf.ok ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 200 } }
            readonly property real want: Math.max(0, caretS.to - width + 6)
            property real scroll: 0
            onWantChanged: scroller.restart()
            Timer { id: scroller; interval: 16; repeat: true; onTriggered: { box.scroll += (box.want - box.scroll) * 0.25; if (Math.abs(box.want - box.scroll) < 0.3) { box.scroll = box.want; stop() } } }

            Item {
                id: layer
                x: -box.scroll
                height: 24
                Row {
                    id: row
                    height: 24
                    Repeater {
                        id: chars
                        model: charModel
                        Text {
                            id: ch
                            required property int index
                            required property int delay
                            required property bool fresh
                            text: kf.glyph(index)
                            color: Theme.text
                            font.pixelSize: 16; font.weight: Font.Medium
                            height: 24
                            verticalAlignment: Text.AlignVCenter
                            transformOrigin: Item.Bottom
                            property real ty: 0
                            property real rot: 0
                            property real sc: 1
                            property real tx: 0
                            transform: [
                                Scale { origin.x: ch.width / 2; origin.y: 24 * 0.8; xScale: ch.sc; yScale: ch.sc },
                                Rotation { origin.x: ch.width / 2; origin.y: 24 * 0.8; angle: ch.rot },
                                Translate { x: ch.tx; y: ch.ty }
                            ]
                            Component.onCompleted: if (fresh && Motion.level > 0) drop.start()
                            // msdrop: 0% y14 r-16 s.5 o0 · 55% y-3 r4 s1.1 o1 · 80% y1 r-1 s.98 · 100% rest
                            SequentialAnimation {
                                id: drop
                                ScriptAction { script: { ch.ty = 14; ch.rot = -16; ch.sc = 0.5; ch.opacity = 0 } }
                                PauseAnimation { duration: ch.delay }
                                ParallelAnimation {
                                    NumberAnimation { target: ch; property: "ty"; to: -3; duration: 275; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0.8, 0.2, 1, 1, 1] }
                                    NumberAnimation { target: ch; property: "rot"; to: 4; duration: 275; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0.8, 0.2, 1, 1, 1] }
                                    NumberAnimation { target: ch; property: "sc"; to: 1.1; duration: 275; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0.8, 0.2, 1, 1, 1] }
                                    NumberAnimation { target: ch; property: "opacity"; to: 1; duration: 275 }
                                }
                                ParallelAnimation {
                                    NumberAnimation { target: ch; property: "ty"; to: 1; duration: 125 }
                                    NumberAnimation { target: ch; property: "rot"; to: -1; duration: 125 }
                                    NumberAnimation { target: ch; property: "sc"; to: 0.98; duration: 125 }
                                }
                                ParallelAnimation {
                                    NumberAnimation { target: ch; property: "ty"; to: 0; duration: 100 }
                                    NumberAnimation { target: ch; property: "rot"; to: 0; duration: 100 }
                                    NumberAnimation { target: ch; property: "sc"; to: 1; duration: 100 }
                                }
                            }
                            // msnope: x -4 r-8 · +4 r6 · -2 · +1 · rest, 0.46 s
                            function nope(ms) { nopeA.delay = ms; drop.stop(); ty = 0; rot = 0; sc = 1; opacity = 1; nopeA.restart() }
                            SequentialAnimation {
                                id: nopeA
                                property int delay: 0
                                PauseAnimation { duration: nopeA.delay }
                                ParallelAnimation { NumberAnimation { target: ch; property: "tx"; to: -4; duration: 92 } NumberAnimation { target: ch; property: "rot"; to: -8; duration: 92 } }
                                ParallelAnimation { NumberAnimation { target: ch; property: "tx"; to: 4; duration: 92 } NumberAnimation { target: ch; property: "rot"; to: 6; duration: 92 } }
                                ParallelAnimation { NumberAnimation { target: ch; property: "tx"; to: -2; duration: 92 } NumberAnimation { target: ch; property: "rot"; to: 0; duration: 92 } }
                                NumberAnimation { target: ch; property: "tx"; to: 1; duration: 92 }
                                NumberAnimation { target: ch; property: "tx"; to: 0; duration: 92 }
                            }
                            // msfly: up 28, 0.6, fades, 0.42 s
                            function fly(ms) { flyA.delay = ms; drop.stop(); flyA.restart() }
                            SequentialAnimation {
                                id: flyA
                                property int delay: 0
                                PauseAnimation { duration: flyA.delay }
                                ParallelAnimation {
                                    NumberAnimation { target: ch; property: "ty"; to: -28; duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.5, 0, 0.75, 0, 1, 1] }
                                    NumberAnimation { target: ch; property: "sc"; to: 0.6; duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.5, 0, 0.75, 0, 1, 1] }
                                    NumberAnimation { target: ch; property: "opacity"; to: 0; duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.5, 0, 0.75, 0, 1, 1] }
                                }
                            }
                        }
                    }
                }
                // removed characters fly off where they were (msout 0.34 s)
                Item {
                    id: ghosts
                    function leave(t, x) {
                        if (Motion.level === 0) return
                        ghostC.createObject(ghosts, { text: t, x: x })
                    }
                    Component {
                        id: ghostC
                        Text {
                            id: g
                            color: Theme.text
                            font.pixelSize: 16; font.weight: Font.Medium
                            height: 24
                            verticalAlignment: Text.AlignVCenter
                            property real ty: 0
                            property real rot: 0
                            property real sc: 1
                            transform: [
                                Scale { origin.x: g.width / 2; origin.y: 19; xScale: g.sc; yScale: g.sc },
                                Rotation { origin.x: g.width / 2; origin.y: 19; angle: g.rot },
                                Translate { y: g.ty }
                            ]
                            ParallelAnimation {
                                running: true
                                NumberAnimation { target: g; property: "ty"; to: -18; duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.5, 0, 0.75, 0, 1, 1] }
                                NumberAnimation { target: g; property: "rot"; to: 20; duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.5, 0, 0.75, 0, 1, 1] }
                                NumberAnimation { target: g; property: "sc"; to: 0.5; duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.5, 0, 0.75, 0, 1, 1] }
                                NumberAnimation { target: g; property: "opacity"; to: 0; duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.5, 0, 0.75, 0, 1, 1] }
                                onFinished: g.destroy()
                            }
                        }
                    }
                }
            }

            // the real input: invisible text, its own caret hidden
            TextInput {
                id: input
                anchors.fill: parent
                color: "transparent"
                selectionColor: Qt.alpha(Theme.text, 0.14)
                selectedTextColor: "transparent"
                cursorVisible: false
                cursorDelegate: Item {}
                font.pixelSize: 16; font.weight: Font.Medium
                clip: false
                selectByMouse: true
                enabled: !kf.busy
                onTextChanged: kf.syncChars()
                onCursorPositionChanged: kf.lastMove = Date.now()
                onAccepted: kf.submit()
                Accessible.name: qsTr("OpenAI key")
            }

            // the spring caret: 2 px, stretched by its speed
            Rectangle {
                readonly property int pos: input.cursorPosition
                readonly property real target: {
                    const n = chars.count
                    if (!n) return 0
                    if (pos < n) return chars.itemAt(pos) ? chars.itemAt(pos).x : 0
                    const l = chars.itemAt(n - 1)
                    return l ? l.x + l.width : 0
                }
                onTargetChanged: caretS.to = target
                readonly property real stretch: Math.min(Math.abs(caretS.velocity) / 80, 7)
                y: 2
                width: 2 + stretch
                height: 20
                radius: 2
                color: Theme.text
                x: caretS.value - box.scroll - (caretS.velocity > 0 ? stretch : 0)
                property bool idle: false
                Timer { interval: 100; repeat: true; running: input.activeFocus; onTriggered: parent.idle = Date.now() - kf.lastMove > 550 && Math.abs(caretS.velocity) < 5 }
                property bool blinkOn: true
                Timer { interval: 500; repeat: true; running: parent.idle && input.activeFocus; onTriggered: parent.blinkOn = !parent.blinkOn; onRunningChanged: parent.blinkOn = true }
                opacity: input.activeFocus && !kf.busy && blinkOn ? 1 : 0
            }
        }

        // the round go button: idle (empty) small and faint
        AbstractButton {
            id: go
            x: field.width - 52; y: 8
            width: 44; height: 44
            opacity: kf.ok ? 0 : input.text.length ? 1 : 0.35
            scale: pressed ? 0.88 : input.text.length ? 1 : 0.82
            Behavior on scale { NumberAnimation { duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 1.56, 0.64, 1, 1, 1] } }
            Behavior on opacity { NumberAnimation { duration: 250 } }
            enabled: !kf.busy
            onClicked: kf.submit()
            Accessible.name: qsTr("Check the key")
            background: Rectangle { radius: 22; color: kf.inverse }
            contentItem: Item {
                Canvas {
                    anchors.centerIn: parent
                    width: 20; height: 20
                    property color c: kf.onInverse
                    onCChanged: requestPaint()
                    onPaint: {
                        const g = getContext("2d"); g.reset(); g.scale(20 / 24, 20 / 24)
                        g.strokeStyle = c; g.lineWidth = 2.2; g.lineCap = "round"; g.lineJoin = "round"
                        g.beginPath(); g.moveTo(5, 12); g.lineTo(19, 12); g.moveTo(13, 6); g.lineTo(19, 12); g.lineTo(13, 18); g.stroke()
                    }
                }
            }
        }

        // done: the tick draws itself and the words come in
        Row {
            anchors.centerIn: parent
            spacing: 8
            opacity: kf.ok ? 1 : 0
            scale: kf.ok ? 1 : 0.9
            Behavior on opacity { SequentialAnimation { PauseAnimation { duration: kf.ok ? 150 : 0 } NumberAnimation { duration: 300 } } }
            Behavior on scale { SequentialAnimation { PauseAnimation { duration: kf.ok ? 150 : 0 } NumberAnimation { duration: 600; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1] } } }
            DrawCheck {
                anchors.verticalCenter: parent.verticalCenter
                width: 20; height: 20
                color: "white"
                lineWidth: 2.6
                progress: kf.ok ? 1 : 0
                Behavior on progress { SequentialAnimation { PauseAnimation { duration: kf.ok ? 300 : 0 } NumberAnimation { duration: kf.ok ? 450 : 0; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.65, 0, 0.35, 1, 1, 1] } } }
            }
            Text { anchors.verticalCenter: parent.verticalCenter; text: kf.okText; color: "white"; font.pixelSize: 16; font.weight: Font.Medium }
        }
    }
    // the line under the field
    Text {
        Layout.fillWidth: true
        Layout.minimumHeight: 18
        text: kf.error
        color: kf.error ? kf.orange : Theme.muted
        font.pixelSize: 13
        wrapMode: Text.Wrap
    }
}
