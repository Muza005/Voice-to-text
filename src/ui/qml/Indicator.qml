import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Window
import VoiceToText.Core

// Recording indicator (SPEC 5), the Morph Island from kit.js: one pill whose width and height are
// springs (width 380/24, height 300/22, softer when shrinking), the content cross-fades while the
// shape morphs. Top right, draggable, never takes focus; a tap stops the recording.
Window {
    id: win
    // The main window is on screen (not hidden to the tray and not minimized).
    property bool mainShown: false
    property string mainText: ""

    width: 300
    height: 76
    color: "transparent"
    // Not owned by the main window: an owned window hides with its owner (window in the tray)
    // and showing it brings the owner to the front on Windows.
    transientParent: null
    onVisibleChanged: App.setOverlayVisible(visible)
    // After a system move the release may never reach us: remember the place whenever it changes.
    onXChanged: if (visible && !Overlay.layerShell) Overlay.remember(win)
    onYChanged: if (visible && !Overlay.layerShell) Overlay.remember(win)
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
           | Qt.NoDropShadowWindowHint
    title: "Voice to text"

    // Wayland drag (layer-shell): a move is applied only after the compositor has shown the
    // previous one. 0 = free to move, 1 = margins set and a frame requested, 2 = that frame was
    // committed, wait for the next one: pointer events after it are in the new coordinates.
    property int moveStage: 0
    property point pendingDelta: Qt.point(0, 0)
    property bool hasPending: false
    function tryMove() {
        if (moveStage !== 0 || !hasPending) return
        hasPending = false
        Overlay.dragBy(win, pendingDelta.x, pendingDelta.y)
        moveStage = 1
        win.requestUpdate()
    }
    onFrameSwapped: {
        if (moveStage === 1) { moveStage = 2; win.requestUpdate() }
        // Positions that came in while waiting may still be in the old coordinates: drop them and
        // move again on the next pointer event.
        else if (moveStage === 2) { moveStage = 0; hasPending = false }
    }
    readonly property var sizes: ({ idle: [126, 36], rec: [250, 44], busy: [286, 56], done: [286, 56], err: [286, 56] })
    property string flash: ""            // "done" or "err" for a moment after the work ends
    property string flashTitle
    property string flashSub
    property bool noSpeechShown: false
    readonly property bool working: Dictation.state !== Dictation.Idle
    // Shown for hotkey dictation, and for any dictation while the main window is out of sight.
    // With the window on screen it shows progress and problems itself.
    // The panel shows its own wave and time, so its recordings need no island.
    readonly property bool forMe: Dictation.source === "hotkey" || (!mainShown && Dictation.source !== "panel")
    readonly property bool wanted: Settings.recordingIndicator && Overlay.supported && ((working && forMe) || flash !== "")
    readonly property string state: flash !== "" ? flash
        : Dictation.state === Dictation.Recording ? "rec"
        : Dictation.state === Dictation.Finishing ? "busy" : "idle"

    function mmss(s) { s = Math.floor(s); return String(Math.floor(s / 60)).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0") }
    function plural(n) {
        return qsTr("%n character(s)", "", n)
    }

    Component.onCompleted: Overlay.setup(win, 16, 16)

    // Keep the window mapped a little after it is no longer wanted so the pill can shrink away.
    onWantedChanged: {
        if (wanted) { hideTimer.stop(); visible = true; island.go(state) }
        else { island.go("idle"); hideTimer.restart() }
    }
    onStateChanged: if (wanted) island.go(state)
    Timer { id: hideTimer; interval: 420; onTriggered: if (!win.wanted) win.visible = false }
    Timer { id: flashTimer; interval: 2200; onTriggered: win.flash = "" }

    Connections {
        target: Dictation
        // silence (B-011): comes just before the empty finished, which then keeps this message
        function onNoSpeech(source) {
            if (!win.forMe) return
            win.noSpeechShown = true
            win.flashTitle = qsTr("No speech was heard")
            win.flashSub = qsTr("Nothing was sent for recognition")
            win.flash = "err"
            flashTimer.restart()
        }
        function onFinished(text, source) {
            if (!win.forMe) return
            if (!text) {
                // an empty result is not a success: a cross, not a tick
                if (!win.noSpeechShown) {
                    win.flashTitle = qsTr("Nothing recognized")
                    win.flashSub = qsTr("Try again a little louder")
                    win.flash = "err"
                    flashTimer.restart()
                }
                win.noSpeechShown = false
                return
            }
            win.noSpeechShown = false
            win.flashTitle = source === "hotkey" ? qsTr("Copied") : qsTr("Done")
            win.flashSub = win.plural(text.length) + ", " + qsTr("text in the field")
            win.flash = "done"
            flashTimer.restart()
        }
        function onProblemChanged() {
            if (Dictation.problem === Dictation.NoProblem || !win.forMe) return
            win.flashTitle = Dictation.problem === Dictation.Offline ? qsTr("No connection")
                           : Dictation.problem === Dictation.MicError ? qsTr("No microphone")
                           : Dictation.problem === Dictation.NoKey ? qsTr("No OpenAI key") : qsTr("OpenAI error")
            win.flashSub = Dictation.problem === Dictation.MicError || Dictation.problem === Dictation.NoKey
                         ? qsTr("Open the window for details") : qsTr("The recording is kept")
            win.flash = "err"
            flashTimer.restart()
        }
    }

    Rectangle {
        id: island
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.top: parent.top
        anchors.topMargin: 6
        property string shown: "idle"
        color: "#1c2027"
        border.color: "#3a404b"
        border.width: 1
        width: w.value * (1 + Math.max(-0.05, Math.min(0.05, -h.velocity / 7000)))
        height: Math.max(h.value, 20)
        radius: Math.min(height / 2, 32)
        scale: press.value
        clip: true

        Spring { id: w; stiffness: 380; damping: 24; value: 126; to: 126 }
        Spring { id: h; stiffness: 300; damping: 22; value: 36; to: 36 }
        Spring { id: press; stiffness: 520; damping: 18; value: 1; to: area.pressed ? 0.96 : 1 }

        function go(next) {
            const sz = win.sizes[next] || win.sizes.idle
            if (next === shown) { press.velocity = -2; return }
            const grow = sz[0] * sz[1] > w.to * h.to
            h.stiffness = 300 * (grow ? 1 : 1.3)
            w.to = sz[0]; h.to = sz[1]
            press.velocity = grow ? -1.6 : -1
            shown = next
            settleTimer.restart()
        }
        // Safety net: if the springs did not reach the target (a stalled frame clock was seen on
        // Windows), snap to the final size and repaint, so the content is never cut.
        Timer {
            id: settleTimer
            interval: 900
            onTriggered: {
                if (Math.abs(w.value - w.to) > 0.5 || Math.abs(h.value - h.to) > 0.5) {
                    w.value = w.to
                    h.value = h.to
                }
                win.contentItem.update()
            }
        }

        // ---- recording: red dot, live wave, time
        Content {
            on: island.shown === "rec"
            RowLayout {
                spacing: 10
                // 10 px dot with a 4 px soft ring (canvas box-shadow 0 0 0 4px), 18 px in all.
                Rectangle {
                    width: 18; height: 18; radius: 9
                    color: Qt.rgba(239 / 255, 68 / 255, 68 / 255, 0.22)
                    Rectangle { anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: "#ef4444" }
                }
                // Canvas: a 245 px wave in a 140 px window, aligned right (newest samples), the left
                // 30 % fading into the pill.
                Item {
                    Layout.preferredWidth: 140
                    Layout.preferredHeight: 24
                    clip: true
                    VoiceWave {
                        x: parent.width - width
                        width: 245
                        height: 24
                        live: island.shown === "rec" && win.visible
                        color: Theme.acc.soft
                    }
                    Rectangle {
                        width: parent.width * 0.3
                        height: parent.height
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: island.color }
                            GradientStop { position: 1; color: Qt.alpha(island.color, 0) }
                        }
                    }
                }
                Text {
                    text: win.mmss(Dictation.elapsedMs / 1000)
                    color: "#eceef2"; font.pixelSize: 14; font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }
        // ---- recognizing: ring with parts done
        Content {
            on: island.shown === "busy"
            RowLayout {
                spacing: 12
                width: Math.min(258, island.width - 24)
                readonly property int total: Math.max(1, Dictation.chunks.length)
                readonly property int done: Dictation.chunks.filter(c => c.state === "done").length
                Item {
                    width: 32; height: 32
                    Canvas {
                        id: ring
                        anchors.fill: parent
                        property real p: parent.parent.done / parent.parent.total
                        Behavior on p { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                        onPChanged: requestPaint()
                        onPaint: {
                            const c = getContext("2d")
                            c.reset()
                            c.lineWidth = 3.5
                            c.lineCap = "round"
                            c.strokeStyle = "rgba(255,255,255,0.14)"
                            c.beginPath(); c.arc(16, 16, 13, 0, Math.PI * 2); c.stroke()
                            c.strokeStyle = Theme.accent
                            c.beginPath(); c.arc(16, 16, 13, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.max(0.04, p)); c.stroke()
                        }
                    }
                }
                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    Text { text: qsTr("Recognizing"); color: "#eceef2"; font.pixelSize: 13; font.weight: Font.Medium }
                    Text {
                        text: qsTr("part %1 of %2").arg(Math.min(parent.parent.done + 1, parent.parent.total)).arg(parent.parent.total)
                        color: "#9aa1ad"; font.pixelSize: 12
                    }
                }
            }
        }
        // ---- done or problem
        Content {
            on: island.shown === "done" || island.shown === "err"
            RowLayout {
                spacing: 12
                width: Math.min(258, island.width - 24)
                Rectangle {
                    width: 32; height: 32; radius: 16
                    color: island.shown === "err" ? "#dc2626" : Theme.accent
                    Icon { anchors.centerIn: parent; name: island.shown === "err" ? "x" : "check"; size: 18; color: "white" }
                }
                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    Text { text: win.flashTitle; color: "#eceef2"; font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                    Text { text: win.flashSub; color: "#9aa1ad"; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                }
            }
        }

        MouseArea {
            id: area
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            property real px: 0
            property real py: 0
            property bool dragged: false
            property real lx: 0
            property real ly: 0
            onPressed: (m) => { px = m.x; py = m.y; dragged = false; win.moveStage = 0; win.hasPending = false }
            onPositionChanged: (m) => {
                const dx = m.x - px, dy = m.y - py
                if (!dragged && Math.abs(dx) + Math.abs(dy) < 4) return
                if (!dragged) {
                    dragged = true
                    if (!Overlay.layerShell) { win.startSystemMove(); return }   // Windows, X11
                }
                // The press point stays under the pointer: the needed move is how far the pointer
                // is from it, in coordinates that already include every move shown so far.
                if (win.moveStage !== 0) return
                win.pendingDelta = Qt.point(dx, dy)
                win.hasPending = true
                win.tryMove()
            }
            onReleased: (m) => {
                if (!dragged) return
                if (!Overlay.layerShell) { Overlay.remember(win); return }
                if (win.moveStage === 0) { win.pendingDelta = Qt.point(m.x - px, m.y - py); win.hasPending = true; win.tryMove() }
            }
            onClicked: {
                if (dragged) return
                if (island.shown === "rec") Dictation.stop()
                else if (island.shown === "done" || island.shown === "err") { win.flash = ""; App.showWindow() }
            }
        }
    }

    // A content layer of the island: fades in 90 ms after the shape starts to morph (D-080, D-092).
    component Content: Item {
        id: cnt
        property bool on: false
        default property alias body: holder.data
        anchors.centerIn: parent
        width: Math.min(holder.childrenRect.width, island.width - 24)
        height: holder.childrenRect.height
        clip: true
        // kit:730-731 (D-080): in — opacity and blur 6 → 0 in .35s ease, scale .9 → 1 in .6s
        // cubic-bezier(.16,1,.3,1), both 90 ms late; out — .14s and .2s ease at once
        property real fade: on ? 1 : 0
        property real grow: on ? 1 : 0
        opacity: fade
        scale: 0.9 + 0.1 * grow
        visible: opacity > 0.01
        Behavior on fade { enabled: Motion.level > 0; SequentialAnimation {
            PauseAnimation { duration: on ? 90 : 0 }
            NumberAnimation { duration: on ? 350 : 140; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.25, 0.1, 0.25, 1, 1, 1] } } }
        Behavior on grow { enabled: Motion.level > 0; SequentialAnimation {
            PauseAnimation { duration: on ? 90 : 0 }
            NumberAnimation { duration: on ? 600 : 200; easing.type: Easing.BezierSpline; easing.bezierCurve: on ? [0.16, 1, 0.3, 1, 1, 1] : [0.25, 0.1, 0.25, 1, 1, 1] } } }
        layer.enabled: fade > 0.01 && fade < 0.99 && Motion.level >= 2
        layer.effect: MultiEffect { blurEnabled: true; blurMax: 12; blur: (1 - cnt.fade) * 0.5; autoPaddingEnabled: true }
        Item { id: holder; width: childrenRect.width; height: childrenRect.height }
    }
}
