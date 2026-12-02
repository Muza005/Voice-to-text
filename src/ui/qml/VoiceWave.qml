import QtQuick
import VoiceToText.Core

// The voice wave from design/prototype/voice.js (Kokonut ai-voice): 48 + 1 bars of 3 px with a 2 px gap,
// a new sample every 70 ms scrolling left, edges faded, bars settle right to left when it stops.
// mode "mic": real loudness from Dictation; "sim": the speech simulator for the empty field.
Item {
    id: w
    property bool live: false
    property string mode: "mic"
    property color color: Theme.accentText

    readonly property int barCount: 48
    readonly property real pitch: 5
    readonly property real rest: 0.12
    // Levels 0 and 1 show a still wave, "Плавно" draws at 30 fps (SPEC 10).
    readonly property bool animated: Motion.level >= 2
    property var samples: []
    property real phase: 0
    property real simGate: 0
    property bool simSpeaking: false
    property real simSwitchAt: 0
    property real clock: 0

    implicitHeight: 32
    clip: true

    function still(i) { return 0.25 + 0.5 * Math.abs(Math.sin(i * 0.55) * Math.cos(i * 0.21)) }
    function simulate() {
        if (clock >= simSwitchAt) {
            simSpeaking = !simSpeaking
            simSwitchAt = clock + (simSpeaking ? 700 + Math.random() * 1600 : 180 + Math.random() * 500)
        }
        simGate += ((simSpeaking ? 1 : 0) - simGate) * 0.35
        const t = clock / 1000
        const syl = Math.abs(Math.sin(t * Math.PI * 4.4 + Math.sin(t * 1.7) * 2))
        return rest + simGate * syl * (0.65 + Math.random() * 0.35) * (1 - rest)
    }
    function nextSample() {
        return mode === "sim" ? simulate() : rest + Dictation.level * (1 - rest)
    }
    function reset() {
        const a = []
        for (let i = 0; i <= barCount; ++i) a.push(rest)
        samples = a
        phase = 0
    }
    Component.onCompleted: reset()
    onLiveChanged: if (live) reset()

    FrameAnimation {
        id: fa
        running: w.live && w.animated && w.visible && w.width > 0
        property real acc: 0
        onTriggered: {
            // "Плавно" redraws 30 times a second, "Максимально" every frame.
            acc += frameTime
            if (Motion.level === 2 && acc < 0.032) return
            const dt = Math.min(acc * 1000, 100)
            acc = 0
            w.clock += dt
            let p = w.phase + dt / 70
            if (p >= 1) {
                const s = w.samples.slice()
                while (p >= 1) { p -= 1; s.shift(); s.push(w.nextSample()) }
                w.samples = s
            }
            w.phase = p
        }
    }

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        // The newest sample enters at the right: when the wave is narrower than its bars, keep the
        // right end in view (cutting it hid the newest bars, the wave seemed a second late).
        x: Math.min(0, w.width - (w.barCount + 1) * w.pitch + 2) + (w.live && w.animated ? -w.phase * w.pitch : 0)
        spacing: 2
        Repeater {
            model: w.barCount + 1
            Rectangle {
                required property int index
                width: 3
                height: w.height
                radius: 1.5
                color: w.color
                // Edge mask: transparent → black 18% … black 92% → transparent.
                readonly property real fx: (x + row.x + 1.5) / Math.max(1, w.width)
                // voice.js: .6 while live, .15 once stopped (D-023)
                opacity: (w.live ? 0.6 : 0.15) * (fx < 0.18 ? Math.max(0, fx / 0.18) : fx > 0.92 ? Math.max(0, (1 - fx) / 0.08) : 1)
                property real target: !w.animated && w.live ? w.still(index)
                                             : w.live ? (w.samples[index] ?? w.rest) : w.rest
                transform: Scale { origin.y: w.height / 2; yScale: target }
                // When it stops the bars settle right to left on an ease-out.
                Behavior on target {
                    enabled: !w.live && w.animated
                    SequentialAnimation {
                        PauseAnimation { duration: (w.barCount - index) * 6 }
                        NumberAnimation { duration: 500; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] }
                    }
                }
            }
        }
    }
}
