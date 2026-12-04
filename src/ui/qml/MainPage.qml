import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import VoiceToText.Core

// Main window. Stage 2: the left pane dictates (button, wave, timer, part strip, audio files,
// recovery of unrecognized recordings). Modes and the result pane get their work in stage 3.
Item {
    id: page
    signal openSettings(string section)
    property string sourceKind: "text"   // voice, text or file: what the left text came from

    // ---- history (SPEC 6)
    // The record the left text belongs to, and the version the right text was saved as.
    property var recordId: -1
    property string recordText: ""
    property var versionId: -1
    property string versionText: ""
    property string versionKind: ""
    signal saved(string message)
    // The launch screen (canvas Splash): parts are hidden, then come in one after another
    // (0.75 s, rising 10 px out of a blur, cubic-bezier .16 1 .3 1, delays from the canvas).
    property string intro: ""                 // "", "hide", "run"
    property real introClock: 0
    FrameAnimation { running: page.intro === "run"; onTriggered: { page.introClock += frameTime; if (page.introClock > 2) page.intro = "" } }
    onIntroChanged: if (intro === "run") introClock = 0
    function enterAt(ms) {
        if (intro === "") return 1
        if (intro === "hide") return 0
        const u = Math.max(0, Math.min(1, (introClock - ms / 1000) / 0.75))
        // cubic-bezier(.16,1,.3,1) is close to an expo out
        return u >= 1 ? 1 : 1 - Math.pow(2, -10 * u)
    }
    // Main @keyframes enter: blur(6px) → none with the rise (D-035); only while it plays, from "smooth" up
    function introBlur(ms) { return intro === "run" && Motion.level >= 2 && enterAt(ms) < 0.999 }
    property alias resultSphere: resultPane.sphere
    property alias resultSphereHidden: resultPane.sphereHidden
    onSaved: (m) => toasts.show(m, m === qsTr("Saved to history") ? Theme.accentText : "#f87171")

    // The record for the current left text: reused while the text is the same, otherwise a new one.
    function ensureRecord() {
        const t = input.text.trim()
        if (!t) return -1
        if (recordId >= 0 && recordText === t) return recordId
        recordId = History.addRecord(sourceKind, t, TextJob.detectLanguage(t), sourceKind === "text" ? 0 : Dictation.lastDurationMs)
        recordText = t
        versionId = -1
        return recordId
    }
    // Saves the result as a version: a manual change of a saved version becomes "Правка".
    function saveResult() {
        const r = resultPane.result.trim()
        if (!r) return false
        const rid = ensureRecord()
        if (rid < 0) return false
        if (versionId >= 0 && versionText === r) return true
        const kind = versionId >= 0 || (versionKind && resultPane.generated && resultPane.generated !== r) ? "edit" : (resultPane.params.mode || versionKind)
        const vid = History.addVersion(rid, kind, r, resultPane.params)
        if (vid < 0) return false
        versionId = vid
        versionText = r
        return true
    }
    // Development screenshots only: a stack of three toasts.
    function devToasts() { toasts.show(qsTr("Copied and saved to history")); toasts.show(qsTr("Saved to history")); toasts.show("Файл разделён на 4 части", "#fbbf24") }
    function devHoverRun() { runBtn.devLift = true }
    function saveNow() {
        const ok = resultPane.result.trim() ? saveResult() : ensureRecord() >= 0
        saved(ok ? qsTr("Saved to history") : qsTr("Could not save"))
    }
    // A short «Copied» card at the bottom right when something was copied by itself (canvas toast).
    function copiedToast() {
        if (Settings.copyToast && Qt.application.state === Qt.ApplicationActive)
            toasts.show(page.recordId >= 0 ? qsTr("Copied and saved to history") : qsTr("Copied"))
    }
    function copyResult() {
        App.copy(resultPane.result)
        if (Settings.saveAfterCopy) saveResult()
    }
    // ---- one result per mode (B-006): switching the mode puts the shown result aside and brings
    // back the one of the new mode, if it was made from the same text; otherwise the empty sphere.
    property var perMode: ({})
    property string resultMode: Settings.mode
    function stashResult() {
        const pm = Object.assign({}, perMode)
        pm[resultMode] = resultPane.result.length > 0
            ? { result: resultPane.result, params: resultPane.params, generated: resultPane.generated,
                sourceText: resultPane.sourceText, sourceLanguage: resultPane.sourceLanguage, sourceKind: resultPane.sourceKind,
                versionId: versionId, versionText: versionText, versionKind: versionKind }
            : undefined
        perMode = pm
    }
    function switchResult(m) {
        if (m === resultMode) return
        stashResult()
        resultMode = m
        const s = perMode[m]
        if (s && s.sourceText === input.text) {
            resultPane.params = s.params
            resultPane.generated = s.generated
            resultPane.sourceText = s.sourceText
            resultPane.sourceLanguage = s.sourceLanguage
            resultPane.sourceKind = s.sourceKind
            resultPane.result = s.result
            versionId = s.versionId
            versionText = s.versionText
            versionKind = s.versionKind
        } else {
            resultPane.result = ""
            resultPane.params = ({})
            resultPane.generated = ""
            versionId = -1
            versionKind = ""
        }
        resultPane.switchNote = ""
    }
    Connections { target: Settings; function onModeChanged() { page.switchResult(Settings.mode) } }

    // Opens a record (and one of its versions) from the history in the editor.
    function openRecord(rec, version) {
        TextJob.cancel()
        if (version && version.kind !== "edit") { switchResult(version.kind); Settings.mode = version.kind }
        perMode = ({})
        input.text = rec.text
        sourceKind = rec.source
        recordId = rec.id
        recordText = rec.text.trim()
        if (version) {
            resultPane.params = version.params || ({ mode: version.kind })
            resultPane.generated = version.text
            resultPane.result = version.text
            versionId = version.id
            versionText = version.text.trim()
            versionKind = version.kind
            resultPane.sourceText = rec.text
        } else {
            resultPane.result = ""
            versionId = -1
        }
    }

    function run() {
        if (TextJob.busy || page.recording || page.finishing) return
        const t = input.text
        if (!t.trim()) { input.forceActiveFocus(); return }
        const detected = TextJob.detectLanguage(t)
        const p = { mode: Settings.mode, length: Settings.paraLength, auto: Settings.paraAuto,
                    strength: Settings.paraStrength, sourceLanguage: detected, owner: "main" }
        if (Settings.mode === "translate") {
            p.target = resultPane.effectiveTarget(detected)
            p.script = Settings.targetScript
        }
        resultPane.sourceText = t
        resultPane.sourceLanguage = detected
        resultPane.sourceKind = page.sourceKind
        if (TextJob.run(t, p)) pendingParams = p
    }
    property var pendingParams: ({})
    function resetAll() {
        TextJob.cancel()
        recordId = -1
        versionId = -1
        input.text = ""
        resultPane.result = ""
        resultPane.params = ({})
        resultPane.switchNote = ""
        page.sourceKind = "text"
        perMode = ({})
    }
    Connections {
        target: TextJob
        function onFinished(result, params) {
            if (params.owner === "panel") return
            // the mode was switched while it ran: the result belongs to that mode, kept for it
            if (page.pendingParams.mode && page.pendingParams.mode !== page.resultMode) {
                const pm = Object.assign({}, page.perMode)
                pm[page.pendingParams.mode] = { result: result, params: page.pendingParams, generated: result,
                    sourceText: resultPane.sourceText, sourceLanguage: resultPane.sourceLanguage, sourceKind: resultPane.sourceKind,
                    versionId: -1, versionText: "", versionKind: page.pendingParams.mode }
                page.perMode = pm
                return
            }
            resultPane.params = page.pendingParams
            resultPane.generated = result
            resultPane.result = result
            page.versionId = -1
            page.versionKind = page.pendingParams.mode
            if (Settings.saveAfterProcess) page.saveResult()
            if (Settings.autoCopyResult) { App.copy(result); page.copiedToast() }
        }
    }
    Shortcut { sequences: ["Ctrl+Return", "Ctrl+Enter"]; onActivated: page.run() }
    Shortcut { sequences: ["Ctrl+=", "Ctrl++"]; onActivated: Settings.fontPx = Settings.fontPx + 1 }
    Shortcut { sequence: "Ctrl+-"; onActivated: Settings.fontPx = Settings.fontPx - 1 }

    // numbers as on the canvas (toLocaleString("ru-RU")): "1 234", not the system "1,234"
    readonly property var numLocale: Qt.locale(Settings.language === "en" ? "en_US" : "ru_RU")
    readonly property bool recording: Dictation.state === Dictation.Recording
    readonly property bool finishing: Dictation.state === Dictation.Finishing || AudioFiles.busy
    readonly property real sec: Dictation.elapsedMs / 1000
    // 10:00 yellow, 14:00 red (SPEC 5).
    readonly property string lvl: sec >= 840 ? "red" : sec >= 600 ? "yellow" : "ok"
    readonly property color lvlColor: lvl === "red" ? "#ef4444" : lvl === "yellow" ? "#f59e0b" : Theme.accentText

    function mmss(s) {
        s = Math.floor(s)
        return String(Math.floor(s / 60)).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0")
    }
    function keyHint() {
        const h = Settings.holdOn ? Settings.holdKey : "", t = Settings.toggleOn ? Settings.toggleKey : ""
        if (h && t) return qsTr("Hold %1 or press %2 in any window. You can also drop an audio file here.").arg(h).arg(t)
        if (h || t) return qsTr("Press %1 in any window. You can also drop an audio file here.").arg(h || t)
        return qsTr("You can also drop an audio file here.")
    }
    function deliver(text, source) {
        if (!text || source === "panel") return
        // New text goes after what is already there, on a new line if that ends a sentence.
        const cur = input.text
        const glue = cur.length === 0 ? "" : /[.!?…]\s*$/.test(cur) ? "\n" : /\s$/.test(cur) ? "" : " "
        const extend = cur.length > 0 && page.recordId >= 0 && page.recordText === cur.trim()
        input.text = cur + glue + text
        input.cursorPosition = input.length
        if (cur.length === 0) page.sourceKind = source === "file" ? "file" : "voice"
        // Dictation from a hotkey is always copied; the window stays where it is (SPEC 5).
        if (source === "hotkey" || Settings.autoCopyVoice) { App.copy(text); page.copiedToast() }
        // Repeated dictation adds to the same record until the field is cleared (SPEC 5).
        if (Settings.saveAfterVoice) {
            if (extend && History.appendToRecord(page.recordId, text, Dictation.lastDurationMs)) page.recordText = input.text.trim()
            else page.ensureRecord()
        }
    }

    Connections {
        target: Dictation
        function onFinished(text, source) { page.deliver(text, source) }
    }
    Connections {
        target: AudioFiles
        function onFailed(reason) { if (AudioFiles.source !== "panel") toasts.show(reason, "#f87171", "", null, 6000) }
    }
    // Silence (B-011): nothing was sent, so nothing comes; say it instead of a quiet empty result.
    Connections {
        target: Dictation
        function onNoSpeech(source) {
            if (source === "panel" || (source === "file" && AudioFiles.source === "panel")) return
            toasts.show(source === "file" ? qsTr("No speech in the file") : qsTr("No speech was heard"), "#fbbf24", "", null, 4000)
        }
    }

    // ---- problems (canvas keyError / noFunds, B-014): a card at the bottom right over the panes,
    // nothing in the layout moves. Shown once the window is in sight, then the problem is cleared
    // so the next one is told again.
    function dictationProblem(p) {
        return {
            text: p === Dictation.NoKey ? qsTr("Add your OpenAI key to dictate.")
                : p === Dictation.BadKey ? qsTr("OpenAI did not accept the key. The recording is kept.")
                : p === Dictation.NoFunds ? qsTr("The OpenAI account is out of money. The recording is kept.")
                : p === Dictation.Offline ? qsTr("No connection to OpenAI. The recording is kept, you can recognize it later.")
                : p === Dictation.MicError ? qsTr("The microphone is not available. Check it in Settings.")
                : qsTr("OpenAI could not recognize the recording. It is kept."),
            action: p === Dictation.NoKey || p === Dictation.BadKey ? qsTr("Open settings")
                  : p === Dictation.MicError ? qsTr("Microphone") : "",
            fn: () => page.openSettings(p === Dictation.MicError ? "voice" : "key"),
            dot: p === Dictation.NoFunds ? "#fbbf24" : "#f87171"
        }
    }
    function textProblem(p) {
        return {
            text: p === TextJob.NoKey ? qsTr("Add your OpenAI key to work with text.")
                : p === TextJob.BadKey ? qsTr("OpenAI did not accept the key.")
                : p === TextJob.NoFunds ? qsTr("The OpenAI account is out of money.")
                : p === TextJob.Offline ? qsTr("No connection to OpenAI. Check the internet and try again.")
                : p === TextJob.TooLong ? qsTr("The text is longer than 100 000 characters.")
                : qsTr("OpenAI could not process the text. Try again."),
            action: p === TextJob.NoKey || p === TextJob.BadKey ? qsTr("Open settings")
                  : p === TextJob.Offline || p === TextJob.ServiceError ? qsTr("Try again") : "",
            fn: () => { if (p === TextJob.NoKey || p === TextJob.BadKey) page.openSettings("key"); else page.run() },
            dot: p === TextJob.NoFunds ? "#fbbf24" : "#f87171"
        }
    }
    function tellProblems() {
        const w = page.Window.window
        if (!page.visible || !w || !w.visible || w.visibility === Window.Minimized) return
        if (Dictation.problem !== Dictation.NoProblem) {
            const d = dictationProblem(Dictation.problem)
            toasts.show(d.text, d.dot, d.action, d.action ? d.fn : null, 8000)
            Qt.callLater(Dictation.clearProblem)
        }
        if (TextJob.problem !== TextJob.NoProblem) {
            const t = textProblem(TextJob.problem)
            toasts.show(t.text, t.dot, t.action, t.action ? t.fn : null, 8000)
            Qt.callLater(TextJob.clearProblem)
        }
    }
    Connections { target: Dictation; function onProblemChanged() { page.tellProblems() } }
    Connections { target: TextJob; function onProblemChanged() { page.tellProblems() } }
    onVisibleChanged: if (visible) Qt.callLater(tellProblems)
    Connections {
        target: page.Window.window
        ignoreUnknownSignals: true
        function onVisibilityChanged() { Qt.callLater(page.tellProblems) }
    }

    // Glass file dialog (canvas "Стекло для Voice to text"): the file goes to recognition as soon
    // as it is chosen; the dialog then says so and closes.
    GlassFileDialog {
        id: fileDialog
        mode: "audio"
        action: (url) => { AudioFiles.read(url); return "" }
    }

    // Canvas main: padding 20 28 28, 16 px between blocks.
    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 20
        anchors.leftMargin: 28
        anchors.rightMargin: 28
        anchors.bottomMargin: 28
        spacing: 16

        ModeBar {
            // intro
            opacity: page.enterAt(90)
            transform: Translate { y: (1 - page.enterAt(90)) * 10 }
            layer.enabled: page.introBlur(90)
            layer.effect: MultiEffect { blurEnabled: true; blurMax: 12; blur: (1 - page.enterAt(90)) * 0.5 }
            Layout.fillWidth: true
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16

            Rectangle {
                id: leftPane
                opacity: page.enterAt(180)
                transform: Translate { y: (1 - page.enterAt(180)) * 10 }
                layer.enabled: page.introBlur(180)
                layer.effect: MultiEffect { blurEnabled: true; blurMax: 12; blur: (1 - page.enterAt(180)) * 0.5 }
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 18
                color: Theme.surface
                // Main:177: always c.border; focus and a dragged file do not recolour it (D-020)
                border.color: Theme.border

                DropArea {
                    id: drop
                    anchors.fill: parent
                    onDropped: (d) => { if (d.hasUrls && !page.recording && !page.finishing) AudioFiles.read(d.urls[0]) }
                }
                // canvas data-ms-drop over the pane: while a file is dragged over it, read and
                // recognized, and for a moment after
                Rectangle {
                    id: dropLayer
                    z: 5
                    anchors.fill: parent
                    radius: 18
                    color: Theme.dark ? Qt.rgba(15 / 255, 17 / 255, 21 / 255, 0.92) : Qt.rgba(1, 1, 1, 0.94)
                    readonly property bool reading: AudioFiles.busy && AudioFiles.source === "file"
                    readonly property bool recognizing: Dictation.state === Dictation.Finishing && Dictation.source === "file"
                    property bool doneShown: false
                    readonly property bool shown: drop.containsDrag || reading || recognizing || doneShown
                    opacity: shown ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    property string fileName: ""
                    Connections {
                        target: AudioFiles
                        function onBusyChanged() { if (AudioFiles.busy && AudioFiles.source === "file") { dropLayer.fileName = AudioFiles.name; dropLayer.doneShown = false } }
                    }
                    Connections {
                        target: Dictation
                        function onFinished(text, source) { if (source === "file") { dropLayer.doneShown = true; doneTimer.restart() } }
                    }
                    Timer { id: doneTimer; interval: 2600; onTriggered: dropLayer.doneShown = false }
                    readonly property var parts: Dictation.chunks
                    readonly property int total: parts.length
                    readonly property int doneParts: parts.filter(c => c.state === "done").length
                    readonly property real durMs: total ? parts[total - 1].endMs : 0
                    function dur(ms) {
                        const m = Math.floor(ms / 60000), sec = Math.round(ms / 1000) % 60
                        return m ? qsTr("%1 min %2 s").arg(m).arg(sec) : qsTr("%1 s").arg(sec)
                    }
                    FileDrop {
                        anchors.fill: parent
                        hot: drop.containsDrag
                        phase: dropLayer.doneShown ? "done" : (dropLayer.reading || dropLayer.recognizing) ? "work" : "idle"
                        progress: dropLayer.reading ? 0.04 : dropLayer.total ? 0.08 + 0.92 * dropLayer.doneParts / dropLayer.total : 0
                        title: phase === "done" ? qsTr("Done, the text is in the field")
                             : phase === "work" ? qsTr("Recognizing %1").arg(dropLayer.fileName)
                             : qsTr("Drop an audio file here")
                        sub: phase === "done" ? dropLayer.fileName + ", " + dropLayer.dur(Dictation.lastDurationMs)
                           : phase === "work" ? (dropLayer.reading ? qsTr("Reading the file") : qsTr("Part %1 of %2, %3").arg(Math.min(dropLayer.total, dropLayer.doneParts + 1)).arg(dropLayer.total).arg(dropLayer.dur(dropLayer.durMs)))
                           : qsTr("MP3, WAV, M4A or OGG, up to 1 hour")
                        onClicked: fileDialog.open()
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: false
                        Layout.preferredHeight: 44
                        Layout.topMargin: 12
                        Layout.leftMargin: 18
                        Layout.rightMargin: 14
                        spacing: 10
                        id: inHead
                        // Too narrow for everything (Uzbek adds the alphabet): the counter keeps only its ring.
                        readonly property bool tight: width < 560
                        Text { text: qsTr("YOUR TEXT"); color: Theme.muted; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.7 }
                        // Language of the text and of dictation: one choice for both (canvas).
                        LangPill { id: langPill; sourceText: input.text }
                        Item { Layout.fillWidth: true }
                        // Characters with a small filling ring (canvas data-ms-limit): orange near the
                        // limit, red over it.
                        RowLayout {
                            spacing: 6
                            Layout.rightMargin: 8
                            // kit:446-477: is-full at >= MAX in --ms-red, is-near from 90 000 in --ms-orange (D-017)
                            readonly property color tone: input.length >= 100000 ? "#ff5a5f" : input.length >= 90000 ? "#ff9f0a" : Theme.text2
                            // canvas data-ms-limit: the ring fills on a 280/22 spring, the number bumps
                            // (1.12 → 1, 520/16) on every change, both shake when the limit is reached
                            Spring { id: limF; stiffness: 280; damping: 22; to: input.length ? Math.max(0.03, Math.min(1, input.length / 100000)) : 0 }
                            Spring { id: limC; stiffness: 520; damping: 16; to: 1; value: 1 }
                            Spring { id: limS; stiffness: 700; damping: 12; to: 0 }
                            property int lastLen: input.length
                            Connections {
                                target: input
                                function onLengthChanged() {
                                    if (Motion.level > 0) limC.jump(Math.max(limC.value, 1.12))
                                    if (input.length >= 100000 && input.length !== parent.lastLen) limS.kick(limS.velocity + 34)
                                    parent.lastLen = input.length
                                }
                            }
                            Canvas {
                                id: ring
                                width: 20; height: 20
                                property real p: Math.max(0, Math.min(1, limF.value))
                                property color c: parent.tone
                                onPChanged: requestPaint()
                                onCChanged: requestPaint()
                                transform: Translate { x: limS.value * 0.5 }
                                onPaint: {
                                    const g = getContext("2d")
                                    g.reset()
                                    // the canvas circle: r 9 of a 24 px box, 2.6 wide, shown at 20 px
                                    const k = 20 / 24
                                    g.lineWidth = 2.6 * k
                                    g.strokeStyle = Theme.dark ? "rgba(255,255,255,0.14)" : "rgba(23,24,26,0.12)"
                                    g.beginPath(); g.arc(10, 10, 9 * k, 0, Math.PI * 2); g.stroke()
                                    if (p > 0) {
                                        g.lineCap = "round"
                                        g.strokeStyle = c
                                        g.beginPath(); g.arc(10, 10, 9 * k, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * p); g.stroke()
                                    }
                                }
                            }
                            Text {
                                visible: !inHead.tight
                                transform: [Translate { x: limS.value * 0.5 }, Scale { origin.x: 0; origin.y: 8; xScale: limC.value; yScale: limC.value }]
                                text: qsTr("%1 of %2").arg(input.length.toLocaleString(page.numLocale, "f", 0)).arg((100000).toLocaleString(page.numLocale, "f", 0))
                                color: input.length >= 90000 ? parent.tone : Theme.muted
                                Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 200 } }
                                font.pixelSize: 12
                                font.features: { "tnum": 1 }
                            }
                        }
                        // copy and clear "your text" (as in the edge panel)
                        IconButton {
                            id: inCopy
                            property bool done: false
                            implicitWidth: 30; implicitHeight: 30
                            enabled: input.length > 0
                            opacity: enabled ? 1 : 0.4
                            tip: qsTr("Copy the text")
                            onClicked: { App.copy(input.text); done = true; inCopyT.restart() }
                            Timer { id: inCopyT; interval: 2000; onTriggered: inCopy.done = false }
                            contentItem: Item { CopyGlyph { anchors.centerIn: parent; size: 16; on: inCopy.done; color: inCopy.hovered ? Theme.text : Theme.muted } }
                        }
                        IconButton {
                            implicitWidth: 30; implicitHeight: 30
                            iconName: "x"
                            iconSize: 16
                            enabled: input.length > 0 && !page.recording
                            opacity: enabled ? 1 : 0.4
                            tip: qsTr("Clear the text")
                            onClicked: input.text = ""
                        }
                        // Font size for both panes: A↓ 100 % A↑
                        Rectangle {
                            implicitHeight: 30
                            implicitWidth: zoomRow.implicitWidth + 4
                            radius: 15
                            color: Theme.bg
                            border.color: Theme.border
                            Row {
                                id: zoomRow
                                anchors.centerIn: parent
                                IconButton { iconName: "a-arrow-down"; iconSize: 16; tip: qsTr("Smaller (Ctrl −)"); implicitWidth: 28; implicitHeight: 26; onClicked: Settings.fontPx = Settings.fontPx - 1 }
                                // Main:209: the percent rolls (data-ms-num, D-014)
                                RollText {
                                    width: 42; height: 26
                                    horizontalAlignment: Text.AlignHCenter
                                    text: Math.round(Settings.fontPx / 17 * 100) + "%"
                                    color: Settings.fontPx === 17 ? Theme.muted : Theme.accentText
                                    pixelSize: 12; weight: Font.DemiBold
                                }
                                IconButton { iconName: "a-arrow-up"; iconSize: 16; tip: qsTr("Larger (Ctrl +)"); implicitWidth: 28; implicitHeight: 26; onClicked: Settings.fontPx = Settings.fontPx + 1 }
                            }
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        // Main:214: label padding 6px 18px (D-022)
                        Layout.leftMargin: 18
                        Layout.rightMargin: 18
                        ScrollView {
                            ScrollBar.vertical: ThinScrollBar {}
                            anchors.fill: parent
                            TextArea {
                                id: input
                                LineHeight { document: input.textDocument; percent: 160 }   // Main:216 line-height 1.6 (D-018)
                                objectName: "dictationInput"
                                color: Theme.text
                                selectionColor: Theme.tint
                                selectedTextColor: Theme.text
                                wrapMode: TextArea.Wrap
                                font.pixelSize: Settings.fontPx
                                background: null
                                onTextChanged: {
                                    if (length === 0) { page.sourceKind = "text"; page.recordId = -1 }
                                    if (text !== App.draft) App.draft = text
                                }
                                Connections {
                                    target: App
                                    function onDraftChanged() { if (input.text !== App.draft) input.text = App.draft }
                                }
                                padding: 0
                                rightPadding: 14
                                topPadding: 8
                                bottomPadding: 10
                            }
                        }
                        // .vt-fade: the text fades out over 10 px at the top and the bottom (D-019)
                        EdgeFade { anchors.fill: parent; tone: Theme.surface }
                        // Empty field: a live wave and the hint, as on the canvas.
                        Column {
                            id: emptyHint
                            anchors.centerIn: parent
                            spacing: 18
                            // Main:217: shown while the field is empty, focused or not (D-021)
                            opacity: input.length === 0 && !page.recording ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: 300 } }
                            VoiceWave {
                                width: 240; height: 32
                                anchors.horizontalCenter: parent.horizontalCenter
                                mode: "sim"
                                live: emptyHint.visible
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: qsTr("Speak or paste text")
                                color: Theme.muted
                                font.pixelSize: 14
                            }
                        }
                    }

                    // Recording row (88 px): button, then either the live layer or the idle hint.
                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: false
                        Layout.preferredHeight: 88
                        Layout.leftMargin: 14
                        Layout.rightMargin: 14
                        spacing: 14

                        AbstractButton {
                            id: recBtn
                            // the ring is a box-shadow on the canvas: it takes no room, the button sits 14 px in (D-012)
                            implicitWidth: 54
                            implicitHeight: 54
                            enabled: !page.finishing
                            Accessible.name: page.recording ? qsTr("Stop recording") : qsTr("Start recording")
                            onClicked: Dictation.toggle("window")
                            scale: pressed ? 0.96 : 1
                            PressBehavior on scale {}
                            background: Item {
                                // 6 px soft ring around the button (box-shadow 0 0 0 6px on the canvas); while
                                // recording the pulse takes its place (.recpulse, D-010)
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.width + 12; height: width; radius: width / 2
                                    color: page.recording ? Qt.rgba(220 / 255, 38 / 255, 38 / 255, 0.22) : Theme.tint
                                    opacity: recPulse.active ? 0 : 1
                                    Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 250 } }
                                }
                                RecPulse { id: recPulse; running: page.recording }
                                Rectangle {
                                    anchors.fill: parent
                                    radius: width / 2
                                    color: page.recording ? "#dc2626" : Theme.accent
                                    opacity: recBtn.enabled ? 1 : 0.5
                                    Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 250 } }
                                }
                            }
                            contentItem: Item {
                                Rectangle {
                                    // Main:226: rect 14 of a 24 box drawn at 18 px = 10.5, radius 2.25 (D-011)
                                    anchors.centerIn: parent
                                    width: 10.5; height: 10.5; radius: 2.25
                                    color: "white"
                                    opacity: page.recording ? 1 : 0
                                    scale: page.recording ? 1 : 0.6
                                    Behavior on opacity { NumberAnimation { duration: 180 } }
                                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                                }
                                Icon {
                                    anchors.centerIn: parent
                                    name: "mic"; size: 24; color: "white"
                                    opacity: page.recording ? 0 : 1
                                    scale: page.recording ? 0.6 : 1
                                    Behavior on opacity { NumberAnimation { duration: 180 } }
                                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                                }
                            }
                        }

                        Item {
                            id: layers
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            // The two layers cross-fade in place, nothing moves the layout (canvas .recl).
                            readonly property bool showRec: page.recording || Dictation.state === Dictation.Finishing
                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 8
                                opacity: layers.showRec ? 1 : 0
                                visible: opacity > 0
                                transform: Translate { y: layers.showRec ? 0 : 6; Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.OutExpo } } }
                                Behavior on opacity { NumberAnimation { duration: 350 } }
                                Item { Layout.fillHeight: true }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 14
                                    VoiceWave {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 32
                                        live: page.recording
                                        color: page.lvlColor
                                        Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 400 } }
                                    }
                                    Text {
                                        textFormat: Text.StyledText
                                        text: "<font color='" + (page.lvl === "ok" ? Theme.text : page.lvlColor) + "'>"
                                              + page.mmss(page.sec) + "</font> <font color='" + Theme.muted + "'>/ 15:00</font>"
                                        font.pixelSize: 16
                                        font.weight: Font.DemiBold
                                        font.features: { "tnum": 1 }
                                    }
                                }
                                RecBar {
                                    Layout.fillWidth: true
                                    sec: page.sec
                                    seg: Settings.chunkSeconds
                                    color: page.lvlColor
                                    warn: page.lvl !== "ok"
                                    recognizedSec: {
                                        let ms = 0
                                        for (const c of Dictation.chunks) if (c.state === "done") ms = c.endMs
                                        return ms / 1000
                                    }
                                }
                                Item { Layout.fillHeight: true }
                            }
                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 2
                                opacity: layers.showRec ? 0 : 1
                                visible: opacity > 0
                                transform: Translate { y: layers.showRec ? -6 : 0; Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.OutExpo } } }
                                Behavior on opacity { NumberAnimation { duration: 350 } }
                                Item { Layout.fillHeight: true }
                                Text {
                                    text: AudioFiles.busy ? qsTr("Reading the audio file…") : qsTr("Press to dictate")
                                    color: Theme.text; font.pixelSize: 14; font.weight: Font.Medium
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: page.keyHint()
                                    color: Theme.muted; font.pixelSize: 12
                                    wrapMode: Text.Wrap          // canvas: the hint wraps to a second line
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                                Item { Layout.fillHeight: true }
                            }
                        }

                        AbstractButton {
                            id: upBtn
                            implicitWidth: 44
                            implicitHeight: 44
                            hoverEnabled: true
                            enabled: !page.recording && !page.finishing
                            Accessible.name: qsTr("Upload an audio file")
                            ToolTip.visible: hovered
                            ToolTip.delay: 600
                            ToolTip.text: qsTr("Upload an audio file")
                            onClicked: fileDialog.open()
                            scale: pressed ? 0.96 : 1
                            PressBehavior on scale {}
                            background: Rectangle {
                                radius: 12
                                color: upBtn.hovered ? Theme.tint : "transparent"
                                border.color: Theme.border
                            }
                            contentItem: Item {
                                Icon { anchors.centerIn: parent; name: "upload"; size: 19; color: upBtn.hovered ? Theme.accentText : Theme.muted; opacity: upBtn.enabled ? 1 : 0.4 }
                            }
                        }
                    }
                }
            }

            ResultPane {
                opacity: page.enterAt(270)
                transform: Translate { y: (1 - page.enterAt(270)) * 10 }
                layer.enabled: page.introBlur(270)
                layer.effect: MultiEffect { blurEnabled: true; blurMax: 12; blur: (1 - page.enterAt(270)) * 0.5 }
                id: resultPane
                Layout.fillWidth: true
                Layout.fillHeight: true
                onOpenSettings: (section) => page.openSettings(section)
                onResetAll: page.resetAll()
                onSaveRequested: page.saveNow()
                onRunRequested: if (runBtn.enabled) page.run()
                onCopyRequested: page.copyResult()
            }
        }

        // Action button, centred, Ctrl+Enter (canvas .runbtn).
        AbstractButton {
            id: runBtn
            Layout.alignment: Qt.AlignHCenter
            Layout.fillHeight: false
            implicitHeight: 52
            implicitWidth: runRow.implicitWidth + 60
            enabled: !TextJob.busy && input.length > 0 && input.length <= 100000 && !page.recording && !page.finishing
            hoverEnabled: true
            onClicked: page.run()
            Accessible.name: runText.text
            property bool devLift: false    // development screenshots: as if hovered
            readonly property bool lift: (hovered || devLift) && enabled && Motion.level > 0
            // canvas .runbtn:active: back down and 0.98 in 0.12 s
            scale: pressed ? 0.98 : 1
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            transform: [
                Translate { y: runBtn.lift && !runBtn.pressed ? -2 : 0; Behavior on y { NumberAnimation { duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1] } } },
                Translate { y: (1 - page.enterAt(360)) * 10 }
            ]
            opacity: page.enterAt(360)
            layer.enabled: page.introBlur(360)
            layer.effect: MultiEffect { blurEnabled: true; blurMax: 12; blur: (1 - page.enterAt(360)) * 0.5 }
            background: Item {
                // the glow: box-shadow 0 12px 30px -8px in the accent, on hover. Its own shape:
                // a shadow taken from the face would also copy the shine, unclipped.
                Rectangle { id: glowShape; anchors.fill: parent; radius: 14; color: Theme.accent; visible: false; layer.enabled: true }
                MultiEffect {
                    source: glowShape
                    anchors.fill: glowShape
                    visible: Motion.level >= 2 && runBtn.lift
                    shadowEnabled: true
                    shadowColor: Theme.accent
                    blurMax: 30
                    shadowBlur: 1.0
                    shadowVerticalOffset: 12
                    shadowScale: 0.88
                    shadowOpacity: runBtn.lift ? 1 : 0
                    Behavior on shadowOpacity { NumberAnimation { duration: 350 } }
                    autoPaddingEnabled: true
                }
                Rectangle {
                    id: face
                    anchors.fill: parent
                    radius: 14
                    color: Theme.accent
                    opacity: runBtn.enabled || TextJob.busy ? 1 : 0.45
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    border.width: runBtn.lift ? 1 : 0
                    border.color: Qt.rgba(1, 1, 1, 0.08)
                    // :hover filter: brightness(1.06), .35s
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: "white"
                        opacity: runBtn.lift ? 0.06 : 0
                        Behavior on opacity { NumberAnimation { duration: 350 } }
                    }
                }
                // the shine (canvas .runbtn::before: linear-gradient 110deg, 30 %…70 %, from -120 % to
                // 120 % in 0.9 s on hover), cut to the button's rounded shape
                Rectangle { id: shineMask; anchors.fill: parent; radius: 14; visible: false; layer.enabled: true }
                Item {
                    anchors.fill: parent
                    visible: Motion.level >= 2
                    layer.enabled: true
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: shineMask; autoPaddingEnabled: false }
                    Rectangle {
                        width: parent.width
                        height: parent.height * 3
                        y: -parent.height
                        rotation: 20
                        x: runBtn.lift ? parent.width * 1.2 : -parent.width * 1.2
                        Behavior on x { NumberAnimation { duration: 900; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1] } }
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.3; color: "transparent" }
                            GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.22) }
                            GradientStop { position: 0.7; color: "transparent" }
                        }
                    }
                }
            }
            contentItem: Item {
              RowLayout {
                id: runRow
                anchors.centerIn: parent
                spacing: 12
                // canvas data-ms-wave: the verb comes in letter by letter and pulses while it works
                // (the part counter is in the result header, "part 1 of 3")
                WaveText {
                    id: runText
                    text: TextJob.busy ? (Settings.mode === "translate" ? qsTr("Translating…") : Settings.mode === "fix" ? qsTr("Fixing…") : qsTr("Paraphrasing…"))
                                       : Settings.mode === "translate" ? qsTr("Translate") : Settings.mode === "fix" ? qsTr("Fix") : qsTr("Paraphrase")
                    on: TextJob.busy
                    color: "white"; pixelSize: 16
                }
                Rectangle {
                    radius: 6
                    implicitHeight: 22
                    // .kbd: 22 px, padding 0 7px, rgba(255,255,255,.18), 12 px / 600, white
                    implicitWidth: kbd.implicitWidth + 14
                    color: Qt.rgba(1, 1, 1, 0.18)
                    Text { id: kbd; anchors.centerIn: parent; text: "Ctrl+Enter"; color: "white"; font.pixelSize: 12; font.weight: Font.DemiBold }
                }
              }
            }
        }
    }

    // ---- unrecognized recordings (canvas recovery, D-026 / B-014): a card at the top centre over
    // the panes for the oldest one, with how many more are waiting; nothing in the layout moves.
    Rectangle {
        id: recovery
        readonly property var list: Dictation.pendingSessions
        readonly property var first: list.length > 0 ? list[0] : null
        property bool hiddenForNow: false
        readonly property bool shown: first !== null && !page.recording && !page.finishing && !hiddenForNow && page.intro === ""
        z: 40
        anchors.horizontalCenter: parent.horizontalCenter
        y: 12
        width: Math.min(520, parent.width - 56)
        implicitHeight: recRow.implicitHeight + 32
        radius: 16
        color: Theme.dark ? "#1c2027" : Theme.surface
        border.color: Theme.border
        visible: enter > 0.01
        // canvas .toast: in from 16 px lower at 0.96 in 0.3 s (cubic-bezier .23 1 .32 1)
        property real enter: shown ? 1 : 0
        Behavior on enter { NumberAnimation { duration: Motion.level === 0 ? 0 : 300; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] } }
        opacity: enter
        transform: [Translate { y: (1 - recovery.enter) * 16 }, Scale { origin.x: recovery.width / 2; origin.y: recovery.height / 2; xScale: 0.96 + 0.04 * recovery.enter; yScale: 0.96 + 0.04 * recovery.enter }]
        Accessible.role: Accessible.AlertMessage
        Accessible.name: recTitle.text
        // keeps the last text while it fades out
        property var shownFirst: null
        onFirstChanged: if (first) shownFirst = first
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }   // nothing goes through to the panes
        RowLayout {
            id: recRow
            x: 18; y: 16
            width: parent.width - 34
            spacing: 14
            Rectangle {
                Layout.alignment: Qt.AlignTop
                implicitWidth: 40; implicitHeight: 40; radius: 12
                color: "#22f59e0b"
                Icon { anchors.centerIn: parent; name: "mic"; size: 20; color: "#f59e0b" }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        id: recTitle
                        Layout.fillWidth: true
                        text: recovery.shownFirst ? qsTr("There is an unrecognized recording %1").arg(page.mmss(recovery.shownFirst.durationMs / 1000)) : ""
                        color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                    }
                    Text {
                        Layout.fillWidth: true
                        text: !recovery.shownFirst ? "" : qsTr("Recorded %1 and not recognized. The sound is kept.").arg(Qt.formatDateTime(recovery.shownFirst.created, "d MMM HH:mm"))
                              + (recovery.list.length > 1 ? " " + qsTr("%n more waiting.", "", recovery.list.length - 1) : "")
                        color: Theme.muted; font.pixelSize: 13; lineHeight: 1.2
                        wrapMode: Text.Wrap
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    RecButton { text: qsTr("Recognize"); filled: true; onClicked: if (recovery.first) Dictation.recognizePending(recovery.first.id) }
                    RecButton { text: qsTr("Later"); outlined: true; onClicked: recovery.hiddenForNow = true }
                    Item { Layout.fillWidth: true }
                    RecButton { text: qsTr("Delete"); onClicked: if (recovery.first) Dictation.deletePending(recovery.first.id) }
                }
            }
        }
    }
    component RecButton: AbstractButton {
        id: rb
        property bool filled: false
        property bool outlined: false
        implicitHeight: 38
        implicitWidth: rbText.implicitWidth + (filled ? 32 : outlined ? 28 : 24)
        hoverEnabled: true
        Accessible.name: text
        scale: pressed ? 0.96 : 1
        PressBehavior on scale {}
        background: Rectangle {
            radius: 10
            color: rb.filled ? Theme.accent : rb.hovered ? Theme.tint : "transparent"
            border.width: rb.outlined ? 1 : 0
            border.color: Theme.border
        }
        contentItem: Text {
            id: rbText
            text: rb.text
            color: rb.filled ? "white" : rb.outlined || rb.hovered ? Theme.text : Theme.muted
            font.pixelSize: 14; font.weight: rb.filled ? Font.DemiBold : Font.Medium
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
    }

    // canvas toasts: bottom right, a stack when there are several, swipe to close
    Toasts { id: toasts }
}
