import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import VoiceToText.Core

// The panel at the screen edge (SPEC 7, canvas EdgePanels). Its own QML engine: Theme follows the
// panel's theme and accent. Blocks (modes, your text, action, result) sit on springs and can be
// reordered in "Виджеты"; tall panels stack them, wide panels put modes and action in a bar.
Window {
    id: pw
    objectName: "edgePanel"
    color: "transparent"
    title: "Voice to text"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    onVisibleChanged: App.setPanelVisible(visible)

    readonly property string side: Edge.slide
    readonly property bool tall: Edge.tall
    // The same "your text" as the main window (kept in App.draft; assignments here must not
    // break a binding, so it follows the draft through a Connections).
    property string text: ""
    onTextChanged: if (text !== App.draft) App.draft = text
    Component.onCompleted: text = App.draft
    Connections { target: App; function onDraftChanged() { if (pw.text !== App.draft) pw.text = App.draft } }
    property string result: ""
    property var resultParams: ({})
    property bool editing: false
    property string popFor: ""            // "paraphrase" / "translate" while its settings are open
    property bool gearOpen: false
    property bool langOpen: false
    readonly property bool menusOpen: gearOpen || langOpen
    property bool hovered: hover.hovered
    property double graceUntil: 0
    readonly property bool busy: editing || popFor !== "" || menusOpen || dragId !== ""

    // ---------- show and hide (canvas: in 0.62 s with a little overshoot, out 0.34 s)
    // EdgePanels:22-23 (D-072): in — transform .62s cubic-bezier(.2,1.18,.34,1), opacity .2s ease;
    // out — .34s cubic-bezier(.4,0,1,1) for both
    property real slideT: Edge.shown ? 1 : 0
    Behavior on slideT {
        NumberAnimation {
            duration: Motion.level === 0 ? 0 : (Edge.shown ? 620 : 340)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Edge.shown ? [0.2, 1.18, 0.34, 1, 1, 1] : [0.4, 0, 1, 1, 1, 1]
        }
    }
    property real fadeT: Edge.shown ? 1 : 0
    Behavior on fadeT {
        NumberAnimation {
            duration: Motion.level === 0 ? 0 : (Edge.shown ? 200 : 340)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Edge.shown ? [0.25, 0.1, 0.25, 1, 1, 1] : [0.4, 0, 1, 1, 1, 1]
        }
    }
    Connections {
        target: Edge
        function onShownChanged() { if (Edge.shown) pw.graceUntil = Date.now() + 900 }
    }
    onHoveredChanged: if (!hovered) hideTimer.restart(); else hideTimer.stop()
    onBusyChanged: if (!busy && !hovered) hideTimer.restart()
    Timer {
        id: hideTimer
        interval: 400
        onTriggered: {
            if (Settings.panelPinned || pw.busy || pw.hovered) return
            if (Date.now() < pw.graceUntil) { restart(); return }
            Edge.hide()
        }
    }

    // ---------- the panel body
    Rectangle {
        id: panel
        // Outer corners are square against the screen edge: the rectangle runs past that edge.
        x: side === "left" ? -16 : 0
        y: side === "top" ? -16 : 0
        width: pw.width + (side === "left" || side === "right" ? 16 : 0)
        height: pw.height + (side === "top" || side === "bottom" ? 16 : 0)
        radius: 16
        color: Theme.bg
        border.color: Theme.border
        opacity: pw.fadeT
        transform: Translate {
            x: side === "right" ? (1 - pw.slideT) * (pw.width + 30) : side === "left" ? -(1 - pw.slideT) * (pw.width + 30) : 0
            y: side === "bottom" ? (1 - pw.slideT) * (pw.height + 30) : side === "top" ? -(1 - pw.slideT) * (pw.height + 30) : 0
        }
        HoverHandler { id: hover }

        Item {
            id: content
            x: (side === "left" ? 16 : 0) + 12
            y: (side === "top" ? 16 : 0) + 10
            width: pw.width - 24
            height: pw.height - 22

            // ================= header
            RowLayout {
                id: header
                width: parent.width
                height: 30
                spacing: 8
                Rectangle {
                    width: 22; height: 22; radius: 7; color: Theme.accent
                    Icon { anchors.centerIn: parent; name: "mic"; size: 13; color: "white" }
                }
                Text { text: "Voice to text"; color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                Item { Layout.fillWidth: true; visible: !pw.editing }
                // Shrinks with an ellipsis so "Done" always stays inside the panel.
                Text { visible: pw.editing; Layout.fillWidth: true; horizontalAlignment: Text.AlignRight; text: qsTr("Drag the blocks"); color: Theme.muted; font.pixelSize: 12; elide: Text.ElideRight }
                AbstractButton {
                    id: done
                    visible: pw.editing
                    implicitHeight: 26; implicitWidth: doneText.implicitWidth + 24
                    onClicked: pw.editing = false
                    background: Rectangle { radius: 8; color: Theme.accent }
                    contentItem: Text { id: doneText; text: qsTr("Done"); color: "white"; font.pixelSize: 12; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                }
                PanelIcon { visible: !pw.editing; iconName: "history"; tip: qsTr("History"); onClicked: Edge.openMain("history") }
                PanelIcon {
                    id: gearBtn
                    visible: !pw.editing
                    iconName: "settings"; tip: qsTr("Panel settings")
                    active: gear.isOpen
                    onClicked: gear.toggle()
                    // the spring menu of the canvas (EdgePanels:132-151, D-003): right 0, top 34, 216 wide
                    SpringMenu {
                        id: gear
                        onIsOpenChanged: pw.gearOpen = isOpen
                        alignRight: true
                        gap: 6
                        menuWidth: 216
                        pad: 5; rowHeight: 34; fontSize: 13; iconSize: 15; radius: 13; rowRadius: 8; rowSide: 9; tickSize: 14
                        iconColor: Theme.muted
                        borderColor: Theme.border
                        model: [
                            { value: "widgets", label: qsTr("Widgets"), icon: "layers" },
                            { value: "theme", label: Theme.dark ? qsTr("Light theme") : qsTr("Dark theme"), icon: Theme.dark ? "sun" : "moon" },
                            { value: "pin", label: qsTr("Do not hide the panel"), icon: "pin", tick: Settings.panelPinned },
                            { value: "all", label: qsTr("All settings"), icon: "settings" }
                        ]
                        onPicked: (id) => {
                            if (id === "widgets") pw.editing = true
                            else if (id === "theme") Settings.panelTheme = Theme.dark ? "light" : "dark"
                            else if (id === "pin") Settings.panelPinned = !Settings.panelPinned
                            else if (id === "all") Edge.openMain("settings", "edge")
                        }
                        footer: Component {
                            Item {
                                implicitHeight: colorRow.implicitHeight + 16
                                Rectangle { width: parent.width; y: 3; height: 1; color: Theme.border }
                                RowLayout {
                                    id: colorRow
                                    x: 9; y: 11
                                    width: parent.width - 18
                                    Text { Layout.fillWidth: true; text: qsTr("Colour"); color: Theme.muted; font.pixelSize: 12 }
                                    Repeater {
                                        model: ["indigo", "coral", "teal", "plum"]
                                        AbstractButton {
                                            id: sw
                                            required property string modelData
                                            readonly property bool on: Theme.accentName === modelData
                                            implicitWidth: 22; implicitHeight: 22
                                            onClicked: Settings.panelAccent = modelData
                                            scale: pressed ? 0.95 : 1
                                            PressBehavior on scale {}
                                            background: Rectangle {
                                                radius: 11; color: "transparent"
                                                border.width: 2; border.color: sw.on ? Theme.text : "transparent"
                                                Rectangle { anchors.centerIn: parent; width: 14; height: 14; radius: 7; color: Theme.accents[sw.modelData].fill }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }                PanelIcon { visible: !pw.editing; iconName: "maximize-2"; tip: qsTr("Open the window"); onClicked: Edge.openMain("main") }
            }

            // ================= blocks
            Item {
                id: body
                y: 38
                width: parent.width
                height: parent.height - 38

                property var order: Settings.panelOrder.split(",")
                // Canvas slots(): tall = modes 36, action 38, the two cards share the rest;
                // wide = a 36 px bar (modes ≤ 430 or 55 %, action ≤ 230 or 30 %) above or below two cards.
                function slots(order) {
                    const g = 8, bw = width, bh = height, fixed = { modes: 36, action: 38 }, r = {}
                    if (pw.tall) {
                        const flex = Math.max(90, (bh - fixed.modes - fixed.action - g * 3) / 2)
                        let y = 0
                        for (const id of order) { const h = fixed[id] || flex; r[id] = { x: 0, y: y, w: bw, h: h }; y += h + g }
                    } else {
                        const small = order.filter(i => fixed[i]), big = order.filter(i => !fixed[i])
                        const barTop = order.indexOf(small[0]) < order.indexOf(big[0])
                        const ch = bh - 36 - g, cy = barTop ? 36 + g : 0, by = barTop ? 0 : ch + g, cw = (bw - g) / 2
                        big.forEach((id, i) => { r[id] = { x: i * (cw + g), y: cy, w: cw, h: ch } })
                        const sw = { modes: Math.min(430, bw * 0.55), action: Math.min(230, bw * 0.3) }
                        small.forEach((id, i) => { r[id] = { x: i === 0 ? 0 : bw - sw[id], y: by, w: sw[id], h: 36 } })
                    }
                    return r
                }
                readonly property var slot: slots(order)
            }
            property string dragId: ""

            Block { id: modesBlk; blockId: "modes"; z: 3
                PanelModes { anchors.fill: parent }
            }
            Block { id: inputBlk; blockId: "input"
                PanelInput { anchors.fill: parent }
            }
            Block { id: actionBlk; blockId: "action"
                PanelAction { anchors.fill: parent }
            }
            Block { id: resultBlk; blockId: "result"
                PanelResult { anchors.fill: parent }
            }

            // Mode settings: Dynamic Menu growing out of the chosen tab.
            ModePopover { id: popover }
        }
    }

    property alias dragId: content.dragId

    // ---------------------------------------------------------------- building blocks
    // A block on springs (canvas: position and size 280/22, while dragged 900/50 and lifted).
    component Block: Item {
        id: blk
        property string blockId
        default property alias inner: holder.data
        readonly property var s: body.slot[blockId] || { x: 0, y: 0, w: 0, h: 0 }
        readonly property bool dragged: content.dragId === blockId
        property real dragX: 0
        property real dragY: 0
        Spring { id: bx; stiffness: blk.dragged ? 900 : 280; damping: blk.dragged ? 50 : 22; to: blk.dragged ? blk.dragX : blk.s.x }
        Spring { id: by; stiffness: blk.dragged ? 900 : 280; damping: blk.dragged ? 50 : 22; to: blk.dragged ? blk.dragY : blk.s.y }
        Spring { id: bw; stiffness: 280; damping: 22; to: blk.s.w }
        Spring { id: bh; stiffness: 280; damping: 22; to: blk.s.h }
        Spring { id: lift; stiffness: 500; damping: 30; to: blk.dragged ? 1 : 0 }
        x: bx.value
        y: body.y + by.value
        width: bw.value
        height: bh.value
        z: dragged ? 10 : (blockId === "modes" ? 3 : 1)
        scale: 1 + 0.035 * lift.value
        // Widgets: each block sways on its own, almost invisibly (canvas jig ±0.18°, cards ±0.12°).
        readonly property var jig: ({ modes: [740, 0.18], input: [920, 0.12], action: [680, 0.18], result: [860, 0.12] })[blockId]
        property real sway: 0
        rotation: pw.editing && !dragged && Motion.level >= 2 ? sway : 0
        SequentialAnimation on sway {
            running: pw.editing && Motion.level >= 2
            loops: Animation.Infinite
            NumberAnimation { to: blk.jig[1]; duration: blk.jig[0]; easing.type: Easing.InOutSine }
            NumberAnimation { to: -blk.jig[1]; duration: blk.jig[0]; easing.type: Easing.InOutSine }
        }
        Item { id: holder; anchors.fill: parent; enabled: !pw.editing }
        Rectangle {
            anchors.fill: parent; anchors.margins: -3
            visible: pw.editing
            radius: 14
            color: "transparent"
            border.width: 1.5
            border.color: Theme.accentText
            opacity: 0.8
        }
        // Drag to reorder while editing.
        MouseArea {
            anchors.fill: parent
            enabled: pw.editing
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property point grab
            onPressed: (m) => { grab = Qt.point(m.x, m.y); blk.dragX = blk.x; blk.dragY = blk.y - body.y; content.dragId = blk.blockId }
            onPositionChanged: (m) => {
                if (!pressed) return
                const p = mapToItem(body, m.x, m.y)
                blk.dragX = p.x - grab.x
                blk.dragY = p.y - grab.y
                // The other blocks make room: move this one to where its centre now is.
                const cx = blk.dragX + blk.width / 2, cy = blk.dragY + blk.height / 2
                const order = body.order.slice()
                let best = blk.blockId, bestD = 1e9
                for (const id of order) {
                    const sl = body.slot[id]
                    const d = Math.hypot(sl.x + sl.w / 2 - cx, sl.y + sl.h / 2 - cy)
                    if (d < bestD) { bestD = d; best = id }
                }
                if (best !== blk.blockId) {
                    const a = order.indexOf(blk.blockId), b = order.indexOf(best)
                    order.splice(a, 1); order.splice(b, 0, blk.blockId)
                    body.order = order
                }
            }
            onReleased: { content.dragId = ""; Settings.panelOrder = body.order.join(",") }
            onCanceled: content.dragId = ""
        }
    }

    component PanelIcon: AbstractButton {
        id: pi
        property string iconName
        property string tip
        property bool active: false
        implicitWidth: 28; implicitHeight: 28
        hoverEnabled: true
        Accessible.name: tip
        ToolTip.visible: hovered && tip.length > 0; ToolTip.delay: 600; ToolTip.text: tip
        background: Rectangle { radius: 8; color: pi.hovered || pi.active ? Theme.tint : "transparent" }
        // "copy" is the canvas copy button: the icon turns into a tick while copyOn.
        property bool copyOn: false
        contentItem: Item {
            Icon { anchors.centerIn: parent; visible: pi.iconName !== "copy"; name: pi.iconName; size: 16; color: pi.hovered || pi.active ? Theme.accentText : Theme.muted }
            CopyGlyph { anchors.centerIn: parent; visible: pi.iconName === "copy"; size: 16; on: pi.copyOn; color: pi.hovered ? Theme.accentText : Theme.muted }
        }
    }

    // ---------------------------------------------------------------- modes
    component PanelModes: Rectangle {
        id: pm
        radius: 11
        color: Theme.surface
        border.color: Theme.border
        readonly property var modes: [
            { id: "paraphrase", full: qsTr("Paraphrase"), short: qsTr("Paraphrase", "short"), settings: true },
            { id: "translate", full: qsTr("Translate"), short: qsTr("Translate", "short"), settings: true },
            { id: "fix", full: qsTr("Fix"), short: qsTr("Fix"), settings: false }
        ]
        readonly property int index: modes.findIndex(m => m.id === Settings.mode)
        readonly property real tabW: (width - 6 - 4) / 3
        // Pill edges on springs (canvas data-springs 700 44 / 460 36).
        // The leading edge on 700/44, the trailing one on 460/36: the pill stretches toward the tab.
        property int prev: index
        onIndexChanged: {
            const fwd = index > prev
            pa.stiffness = fwd ? 460 : 700; pa.damping = fwd ? 36 : 44
            pb.stiffness = fwd ? 700 : 460; pb.damping = fwd ? 44 : 36
            prev = index
        }
        Spring { id: pa; stiffness: 700; damping: 44; to: 3 + pm.index * (pm.tabW + 2) }
        Spring { id: pb; stiffness: 460; damping: 36; to: 3 + pm.index * (pm.tabW + 2) + pm.tabW }
        Rectangle { x: pa.value; y: 3; width: Math.max(0, pb.value - pa.value); height: pm.height - 6; radius: 8; color: Theme.accent }
        Row {
            x: 3; y: 3
            spacing: 2
            Repeater {
                model: pm.modes
                AbstractButton {
                    id: tab
                    required property var modelData
                    required property int index
                    readonly property bool on: pm.index === index
                    width: pm.tabW; height: pm.height - 6
                    hoverEnabled: true
                    onClicked: {
                        if (on && modelData.settings) pw.popFor = pw.popFor === modelData.id ? "" : modelData.id
                        else { Settings.mode = modelData.id; pw.popFor = "" }
                    }
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: on
                    Accessible.name: modelData.full
                    contentItem: RowLayout {
                        spacing: 5
                        Item { Layout.fillWidth: true }
                        // The full name when it fits next to the two lines, otherwise the short one.
                        TextMetrics { id: fullM; text: tab.modelData.full; font.pixelSize: 12; font.weight: Font.DemiBold }
                        Text {
                            readonly property real room: tab.width - 12 - (tab.modelData.settings ? 17 : 0)
                            text: fullM.advanceWidth <= room ? tab.modelData.full : tab.modelData.short
                            color: tab.on ? "white" : tab.hovered ? Theme.text : Theme.muted
                            font.pixelSize: 12; font.weight: Font.DemiBold
                            elide: Text.ElideRight; Layout.maximumWidth: room
                        }
                        // Two short lines: this tab has settings, press it again (SPEC 7).
                        Item {
                            visible: tab.modelData.settings
                            width: 12; height: 12
                            opacity: tab.on ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 250 } }
                            Rectangle { x: 1; y: 3; width: 10; height: 2; radius: 1; color: "white" }
                            Rectangle { x: 1; y: 7; width: 10; height: 2; radius: 1; color: "white" }
                        }
                        Item { Layout.fillWidth: true }
                    }
                    background: null
                }
            }
        }
    }

    // ---------------------------------------------------------------- your text
    component PanelInput: Rectangle {
        id: inp
        radius: 12
        color: Theme.surface
        border.color: field.activeFocus ? Theme.accentText : Theme.border
        readonly property bool recording: Dictation.state === Dictation.Recording && Dictation.source === "panel"
        readonly property bool finishing: (Dictation.state === Dictation.Finishing && Dictation.source === "panel")
                                          || (AudioFiles.busy && AudioFiles.source === "panel")
        property string fileError: ""
        Connections {
            target: AudioFiles
            function onFailed(reason) { if (AudioFiles.source === "panel") { inp.fileError = reason; errTimer.restart() } }
        }
        Timer { id: errTimer; interval: 6000; onTriggered: inp.fileError = "" }
        DropArea {
            anchors.fill: parent
            onDropped: (d) => { if (d.hasUrls && Dictation.state === Dictation.Idle && !AudioFiles.busy) AudioFiles.read(d.urls[0], "panel") }
        }
        Connections {
            target: Dictation
            function onFinished(text, source) {
                if (source !== "panel" || !text) return
                const cur = pw.text
                pw.text = cur + (cur.length === 0 ? "" : /[.!?…]\s*$/.test(cur) ? "\n" : " ") + text
                if (Settings.autoCopyVoice) App.copy(text)
            }
            // silence: nothing was sent, say so instead of looking done (B-011)
            function onNoSpeech(source) {
                if (source !== "panel" && !(source === "file" && AudioFiles.source === "panel")) return
                inp.fileError = source === "file" ? qsTr("No speech in the file") : qsTr("No speech was heard")
                errTimer.restart()
            }
        }
        ColumnLayout {
            anchors.fill: parent
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                Layout.topMargin: 6
                Layout.leftMargin: 10
                Layout.rightMargin: 8
                spacing: 6
                Text { text: qsTr("YOUR TEXT"); color: Theme.muted; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 0.55 }
                // the language: a spring dropdown, as in the window (D-003, D-013)
                LangPill { compact: true; sourceText: pw.text; onOpenChanged: pw.langOpen = open }
                Item { Layout.fillWidth: true }
                RowLayout {
                    spacing: 6
                    readonly property color tone: pw.text.length >= 100000 ? "#ff5a5f" : pw.text.length >= 90000 ? "#ff9f0a" : Theme.text2   // D-017
                    // the filling ring (canvas data-ms-limit)
                    Canvas {
                        width: 16; height: 16
                        property real p: Math.min(1, pw.text.length / 100000)
                        property color c: parent.tone
                        property bool dk: Theme.dark
                        onPChanged: requestPaint()
                        onCChanged: requestPaint()
                        onDkChanged: requestPaint()
                        onPaint: {
                            const g = getContext("2d")
                            g.reset()
                            g.lineWidth = 2.2
                            g.strokeStyle = Theme.dark ? "rgba(255,255,255,0.14)" : "rgba(23,24,26,0.12)"
                            g.beginPath(); g.arc(8, 8, 6.4, 0, Math.PI * 2); g.stroke()
                            if (p > 0) {
                                g.lineCap = "round"
                                g.strokeStyle = c
                                g.beginPath(); g.arc(8, 8, 6.4, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.max(p, 0.01)); g.stroke()
                            }
                        }
                    }
                    Text {
                        visible: inp.width >= 380
                        readonly property var loc: Qt.locale(Settings.language === "en" ? "en_US" : "ru_RU")
                        text: pw.text.length.toLocaleString(loc, "f", 0) + " / " + (100000).toLocaleString(loc, "f", 0)
                        color: pw.text.length >= 90000 ? parent.tone : Theme.muted
                        font.pixelSize: 11; font.features: { "tnum": 1 }
                    }
                }
                // Copy and clear "your text".
                PanelIcon {
                    id: inCopy
                    property bool done: false
                    implicitWidth: 24; implicitHeight: 24
                    enabled: pw.text.length > 0
                    opacity: enabled ? 1 : 0.4
                    iconName: "copy"
                    copyOn: done
                    tip: qsTr("Copy the text")
                    onClicked: { App.copy(pw.text); done = true; inCopyT.restart() }
                    Timer { id: inCopyT; interval: 1600; onTriggered: inCopy.done = false }
                }
                PanelIcon {
                    implicitWidth: 24; implicitHeight: 24
                    enabled: pw.text.length > 0 && !inp.recording
                    opacity: enabled ? 1 : 0.4
                    iconName: "x"
                    tip: qsTr("Clear the text")
                    onClicked: pw.text = ""
                }
            }
            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ScrollBar.vertical: ThinScrollBar {}
                TextArea {
                    id: field
                    text: pw.text
                    onTextChanged: if (text !== pw.text) pw.text = text
                    placeholderText: qsTr("Speak or paste text")
                    placeholderTextColor: Theme.muted
                    color: Theme.text
                    selectionColor: Theme.tint
                    selectedTextColor: Theme.text
                    wrapMode: TextArea.Wrap
                    font.pixelSize: 14
                    background: null
                    leftPadding: 10; rightPadding: 14; topPadding: 6; bottomPadding: 8
                }
            }
            // record row: the button, the wave and the time stay in place; the wave and the strip
            // brighten when recording starts (SPEC 7: nothing moves).
            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: 8
                Layout.topMargin: 6
                spacing: 6
                Text {
                    visible: inp.fileError.length > 0
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: inp.fileError
                    color: Theme.danger; font.pixelSize: 12
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    AbstractButton {
                        id: rec
                        implicitWidth: 30; implicitHeight: 30
                        enabled: !inp.finishing && (Dictation.state === Dictation.Idle || inp.recording)
                        Accessible.name: inp.recording ? qsTr("Stop and recognize") : qsTr("Start recording")
                        onClicked: inp.recording ? Dictation.stop() : Dictation.start("panel")
                        scale: pressed ? 0.95 : 1
                        PressBehavior on scale {}
                        background: Item {
                            // .recon: recpulse 1.2 s, 0 → 8 px of rgba(239,68,68,.45) (D-071)
                            RecPulse { running: inp.recording; spread: 8; period: 1200; tone: "#ef4444" }
                            Rectangle { anchors.fill: parent; radius: 15; color: inp.recording ? "#dc2626" : Theme.tint; Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 200 } } }
                        }
                        contentItem: Item {
                            Icon { anchors.centerIn: parent; visible: !inp.recording; name: "mic"; size: 15; color: Theme.accentText }
                            Row {
                                anchors.centerIn: parent; visible: inp.recording; spacing: 3
                                Rectangle { width: 4; height: 12; radius: 1.5; color: "white" }
                                Rectangle { width: 4; height: 12; radius: 1.5; color: "white" }
                            }
                        }
                    }
                    VoiceWave {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        live: inp.recording
                        color: inp.recording || inp.finishing ? Theme.accentText : Theme.muted   // EdgePanels:601
                        opacity: inp.recording ? 1 : 0.35
                        Behavior on opacity { NumberAnimation { duration: 350 } }
                    }
                    Text {
                        textFormat: Text.StyledText
                        text: "<font color='" + Theme.text + "'>" + mmss(inp.recording || inp.finishing ? Dictation.elapsedMs / 1000 : 0) + "</font> <font color='" + Theme.muted + "'>/ 15:00</font>"
                        font.pixelSize: 12; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
                        function mmss(s) { s = Math.floor(s); return String(Math.floor(s / 60)).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0") }
                    }
                    PanelIcon {
                        iconName: "upload"
                        tip: qsTr("Recognize an audio file")
                        enabled: Dictation.state === Dictation.Idle && !AudioFiles.busy
                        opacity: enabled ? 1 : 0.4
                        onClicked: panelFiles.open()
                    }
                }
                RecBar {
                    Layout.fillWidth: true
                    spacing: 2
                    sec: inp.recording || inp.finishing ? Dictation.elapsedMs / 1000 : 0
                    seg: Settings.chunkSeconds
                    opacity: inp.recording || inp.finishing ? 1 : 0.4
                    Behavior on opacity { NumberAnimation { duration: 350 } }
                }
            }
        }
    }

    // ---------------------------------------------------------------- action
    component PanelAction: AbstractButton {
        id: act
        readonly property bool mine: TextJob.busy && TextJob.owner === "panel"
        enabled: !TextJob.busy && pw.text.trim().length > 0
        hoverEnabled: true
        onClicked: pw.run()
        // EdgePanels:47-51 .runbtn (D-073): up 1 px in .35s cubic-bezier(.16,1,.3,1), the shine in .9s,
        // brightness 1.06 on hover, scale(.98) in .12s on press
        readonly property bool lift: hovered && enabled && Motion.level > 0
        scale: pressed ? 0.98 : 1
        Behavior on scale { enabled: Motion.level > 0; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        background: Rectangle {
            radius: 11
            color: Theme.accent
            opacity: act.enabled || act.mine ? 1 : 0.45
            clip: true
            transform: Translate { y: act.lift && !act.pressed ? -1 : 0; Behavior on y { NumberAnimation { duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1] } } }
            Rectangle {
                anchors.fill: parent; radius: parent.radius; color: "white"
                opacity: act.lift ? 0.06 : 0
                Behavior on opacity { NumberAnimation { duration: 350 } }
            }
            Rectangle {
                width: parent.width * 0.4
                height: parent.height * 2
                y: -parent.height / 2
                rotation: 20
                x: act.lift ? parent.width * 1.2 : -width * 1.5
                visible: Motion.level >= 2
                Behavior on x { NumberAnimation { duration: 900; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1] } }
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.22) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
        }
        contentItem: Item {
            RowLayout {
                anchors.centerIn: parent
                spacing: 8
                WaveText {
                    text: act.mine ? (Settings.mode === "translate" ? qsTr("Translating…") : Settings.mode === "fix" ? qsTr("Fixing…") : qsTr("Paraphrasing…"))
                                   : Settings.mode === "translate" ? qsTr("Translate") : Settings.mode === "fix" ? qsTr("Fix") : qsTr("Paraphrase")
                    on: act.mine
                    color: "white"; pixelSize: 13
                }
                Rectangle {
                    radius: 5; implicitHeight: k.implicitHeight + 2; implicitWidth: k.implicitWidth + 10
                    color: Qt.rgba(1, 1, 1, 0.18)
                    Text { id: k; anchors.centerIn: parent; text: "Ctrl Enter"; color: "white"; font.pixelSize: 11; font.weight: Font.DemiBold }
                }
            }
        }
    }
    Shortcut { sequences: ["Ctrl+Return", "Ctrl+Enter"]; onActivated: pw.run() }
    FileDialog {
        id: panelFiles
        title: qsTr("Choose an audio file")
        nameFilters: [qsTr("Audio (*.mp3 *.wav *.m4a *.ogg *.opus *.flac *.webm *.aac)"), qsTr("All files (*)")]
        onAccepted: AudioFiles.read(selectedFile, "panel")
    }

    // Development screenshots only (VT_PANEL).
    function devState(s) {
        text = "короче завтра созвон переносится на три часа потому что у Димы встреча с клиентом, скинь пожалуйста всем в чат и напомни про отчёт"
        if (s === "edit") editing = true
        else if (s === "para") popFor = "paraphrase"
        else if (s === "tr") { Settings.mode = "translate"; popFor = "translate" }
        else if (s === "result") result = "Завтрашний созвон переносится на 15:00: у Димы встреча с клиентом. Напиши, пожалуйста, об этом в общий чат и напомни всем про отчёт."
    }

    function run() {
        if (TextJob.busy || !text.trim()) return
        const detected = TextJob.detectLanguage(text)
        const p = { mode: Settings.mode, length: Settings.paraLength, auto: Settings.paraAuto, strength: Settings.paraStrength,
                    sourceLanguage: detected, owner: "panel" }
        if (Settings.mode === "translate") {
            if (detected && Settings.target === detected) Settings.target = detected === "ru" ? "en" : "ru"
            p.target = Settings.target
            p.script = Settings.targetScript
        }
        if (TextJob.run(text, p)) { result = ""; resultParams = p }
    }
    Connections {
        target: TextJob
        function onFinished(r, params) {
            if (params.owner !== "panel") return
            pw.result = r
            if (Settings.autoCopyResult) App.copy(r)
            if (Settings.saveAfterProcess) {
                const rid = History.addRecord("text", pw.text.trim(), params.sourceLanguage || "")
                if (rid >= 0) History.addVersion(rid, params.mode, r, params)
            }
        }
    }

    // ---------------------------------------------------------------- result
    component PanelResult: Rectangle {
        id: res
        radius: 12
        color: Theme.surface
        border.color: out.activeFocus ? Theme.accentText : Theme.border
        readonly property bool mine: TextJob.busy && TextJob.owner === "panel"
        property bool saved: false
        ColumnLayout {
            anchors.fill: parent
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                Layout.topMargin: 5
                Layout.leftMargin: 10
                Layout.rightMargin: 5
                spacing: 4
                Text {
                    Layout.fillWidth: true
                    text: Settings.mode === "translate" ? qsTr("TRANSLATION") : Settings.mode === "fix" ? qsTr("FIXED") : qsTr("RESULT")
                    color: Theme.muted; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 0.55
                }
                PanelIcon {
                    id: resCopy
                    property bool done: false
                    visible: pw.result.length > 0
                    iconName: "copy"; copyOn: done; tip: qsTr("Copy")
                    onClicked: { App.copy(pw.result); done = true; resCopyT.restart(); if (Settings.saveAfterCopy) res.save() }
                    Timer { id: resCopyT; interval: 2000; onTriggered: resCopy.done = false }
                }
                // EdgePanels:52-57 .savemini (D-074): on hover or once saved a gradient square grows
                // .55 → 1 (cubic-bezier(.34,1.56,.64,1), .3s) and the bookmark shrinks to .6 and fades
                AbstractButton {
                    id: saveMini
                    visible: pw.result.length > 0
                    implicitWidth: 28; implicitHeight: 28
                    hoverEnabled: true
                    Accessible.name: qsTr("Save to history")
                    ToolTip.visible: hovered; ToolTip.delay: 600; ToolTip.text: Accessible.name
                    onClicked: res.save()
                    readonly property bool on: hovered || res.saved
                    scale: pressed ? 0.95 : 1
                    PressBehavior on scale {}
                    background: null
                    contentItem: Item {
                        Icon {
                            anchors.centerIn: parent; name: "bookmark"; size: 15; color: Theme.muted
                            opacity: saveMini.on ? 0 : 1
                            scale: saveMini.on ? 0.6 : 1
                            Behavior on opacity { NumberAnimation { duration: 180 } }
                            Behavior on scale { enabled: Motion.level > 0; NumberAnimation { duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1] } }
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            gradient: Gradient {
                                GradientStop { position: 0; color: Theme.accentText }
                                GradientStop { position: 1; color: Theme.accent }
                            }
                            opacity: saveMini.on ? 1 : 0
                            scale: saveMini.on ? 1 : 0.55
                            Behavior on opacity { NumberAnimation { duration: 180 } }
                            Behavior on scale { enabled: Motion.level > 0; NumberAnimation { duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 1.56, 0.64, 1, 1, 1] } }
                            Icon { anchors.centerIn: parent; name: "bookmark"; filled: true; size: 12; color: "white" }
                        }
                    }
                }
                PanelIcon { visible: pw.result.length > 0; iconName: "rotate-ccw"; tip: qsTr("Reset"); onClicked: { pw.result = ""; pw.text = "" } }
            }
            ScrollView {
                visible: pw.result.length > 0 || (res.mine && TextJob.partial.length > 0)
                Layout.fillWidth: true
                Layout.fillHeight: true
                ScrollBar.vertical: ThinScrollBar {}
                TextArea {
                    id: out
                    text: res.mine ? TextJob.partial : pw.result
                    readOnly: res.mine
                    onTextChanged: if (!res.mine && text !== pw.result) pw.result = text
                    color: Theme.text
                    selectionColor: Theme.tint
                    selectedTextColor: Theme.text
                    wrapMode: TextArea.Wrap
                    font.pixelSize: 14
                    background: null
                    leftPadding: 10; rightPadding: 14; topPadding: 6; bottomPadding: 8
                }
            }
            // the canvas sphere: idle in the panel accent, amber while the panel's request runs
            Sphere {
                // the pointer from a passive handler (the sphere itself takes no hover)
                HoverHandler { id: sphereHover }
                pointerIn: interactive && sphereHover.hovered
                pointer: sphereHover.point.position
                visible: !(pw.result.length > 0 || (res.mine && TextJob.partial.length > 0))
                Layout.fillWidth: true
                Layout.fillHeight: true
                phase: res.mine ? "thinking" : "idle"
                color: res.mine ? "#fbbf24" : Theme.accentText
                Behavior on color { ColorAnimation { duration: 500 } }
            }
        }
        function save() {
            const rid = History.addRecord("text", pw.text.trim(), pw.resultParams.sourceLanguage || "")
            if (rid >= 0) History.addVersion(rid, pw.resultParams.mode || Settings.mode, pw.result, pw.resultParams)
            saved = true
            savedTimer.restart()
        }
        Timer { id: savedTimer; interval: 1600; onTriggered: res.saved = false }
    }

    // ---------------------------------------------------------------- mode settings popover
    component ModePopover: Rectangle {
        id: pop
        readonly property bool open: pw.popFor !== ""
        readonly property int tabIndex: pw.popFor === "translate" ? 1 : 0
        readonly property real tabW: (modesBlk.width - 10) / 3
        // From the tab (closed) to a card under the bar (open), on the Dynamic Menu springs
        // (width 320/26, height 240/22, x 380/24).
        readonly property real openW: Math.min(320, content.width)
        readonly property real openH: pw.popFor === "translate" ? (Settings.target === "uz" ? 152 : 118) : 168
        Spring { id: px; stiffness: 380; damping: 24; to: pop.open ? Math.min(modesBlk.x + 3 + pop.tabIndex * (pop.tabW + 2), content.width - pop.openW) : modesBlk.x + 3 + pop.tabIndex * (pop.tabW + 2) }
        Spring { id: pwid; stiffness: 320; damping: 26; to: pop.open ? pop.openW : pop.tabW }
        Spring { id: phei; stiffness: 240; damping: 22; to: pop.open ? pop.openH : 28 }
        x: px.value
        y: modesBlk.y + 3
        width: pwid.value
        height: phei.value
        visible: open || phei.value > 29
        z: 20
        radius: 10
        color: Theme.accent
        border.color: Theme.border2
        border.width: pop.open ? 1 : 0
        clip: true
        RowLayout {
            width: parent.width
            height: 28
            Text { Layout.leftMargin: 10; Layout.fillWidth: true; text: pw.popFor === "translate" ? qsTr("Translate") : qsTr("Paraphrase"); color: "white"; font.pixelSize: 12; font.weight: Font.DemiBold }
            AbstractButton {
                Layout.rightMargin: 8
                implicitWidth: 16; implicitHeight: 16
                onClicked: pw.popFor = ""
                Accessible.name: qsTr("Close the mode settings")
                contentItem: Item {
                    Rectangle { anchors.centerIn: parent; width: 11; height: 2; radius: 1; color: "white"; rotation: pop.open ? 45 : 0; Behavior on rotation { NumberAnimation { duration: 250 } } }
                    Rectangle { anchors.centerIn: parent; width: 11; height: 2; radius: 1; color: "white"; rotation: pop.open ? -45 : 0; Behavior on rotation { NumberAnimation { duration: 250 } } }
                }
                background: null
            }
        }
        Rectangle {
            y: 30
            width: parent.width
            height: parent.height - 30
            color: Theme.surface
            opacity: pop.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                anchors.topMargin: 8
                spacing: 10
                // paraphrase: length + Auto, strength
                ColumnLayout {
                    visible: pw.popFor === "paraphrase"
                    Layout.fillWidth: true
                    spacing: 6
                    RowLayout {
                        Text { Layout.fillWidth: true; text: qsTr("Length"); color: Theme.muted; font.pixelSize: 12 }
                        Text { text: Settings.paraAuto ? qsTr("auto") : Settings.paraLength + "%"; color: Settings.paraAuto ? Theme.muted : Theme.text; font.pixelSize: 12; font.weight: Font.DemiBold }
                    }
                    RowLayout {
                        spacing: 8
                        JellySlider {
                            id: plen
                            Layout.fillWidth: true
                            from: 25; to: 175; stepSize: 5; markStep: 5
                            majors: [25, 100, 175]
                            suffix: "%"
                            value: Settings.paraLength
                            enabled: !Settings.paraAuto
                            onMoved: (v) => Settings.paraLength = v
                        }
                        AbstractButton {
                            implicitWidth: 28; implicitHeight: 28
                            checked: Settings.paraAuto
                            onClicked: Settings.paraAuto = !Settings.paraAuto
                            Accessible.name: qsTr("Auto: the length is chosen by meaning")
                            background: Rectangle { radius: 8; color: parent.checked ? Theme.accent : Theme.bg; border.color: parent.checked ? Theme.accent : Theme.border }
                            contentItem: Item { Icon { anchors.centerIn: parent; name: "sparkles"; size: 15; color: parent.parent.checked ? "white" : Theme.muted } }
                        }
                    }
                    Seg {
                        Layout.fillWidth: true
                        fill: true
                        tabHeight: 24
                        outline: true
                        sidePad: 6
                        fontWeight: Font.Medium
                        model: [{ label: qsTr("Slightly"), value: "light" }, { label: qsTr("Noticeably"), value: "notable" }, { label: qsTr("Retell"), value: "retell" }]
                        value: Settings.paraStrength
                        onPicked: (v) => Settings.paraStrength = v
                    }
                }
                // translate: 2×2 targets, Uzbek alphabet
                GridLayout {
                    visible: pw.popFor === "translate"
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 6
                    rowSpacing: 6
                    Repeater {
                        model: [["en", "English"], ["ru", "Русский"], ["tr", "Türkçe"], ["uz", "Oʻzbekcha"]]
                        AbstractButton {
                            id: tg
                            required property var modelData
                            readonly property bool on: Settings.target === modelData[0]
                            Layout.fillWidth: true
                            implicitHeight: 30
                            hoverEnabled: true
                            onClicked: Settings.target = modelData[0]
                            background: Rectangle { radius: 8; color: tg.on ? Theme.tint : "transparent"; border.color: tg.on ? Theme.accentText : Theme.border }
                            contentItem: RowLayout {
                                Text { Layout.leftMargin: 9; Layout.fillWidth: true; text: tg.modelData[1]; color: tg.on ? Theme.accentText : Theme.text; font.pixelSize: 13; font.weight: Font.DemiBold }
                                Icon { Layout.rightMargin: 9; visible: tg.on; name: "check"; size: 13; color: Theme.accentText }
                            }
                        }
                    }
                }
                RowLayout {
                    visible: pw.popFor === "translate" && Settings.target === "uz"
                    Layout.fillWidth: true
                    Text { Layout.fillWidth: true; text: qsTr("Alphabet"); color: Theme.muted; font.pixelSize: 12 }
                    Seg {
                        tabHeight: 24; sidePad: 10
                        squash: true
                        model: [{ label: "Lotin", value: "latin" }, { label: "Кирилл", value: "cyrillic" }]
                        value: Settings.targetScript
                        onPicked: (v) => Settings.targetScript = v
                    }
                }
            }
        }
    }
}
