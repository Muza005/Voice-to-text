import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Shapes
import VoiceToText.Core

// The glass file dialog (canvas "Стекло для Voice to text — прототип", GlassApp.dc.html): one window
// for choosing an audio file, restoring the history from a copy and saving a copy. Every size,
// colour and timing below is the canvas one; the CSS curve cubic-bezier(.34,1.56,.64,1) is
// `spring`, "ease" is `ease`.
//
// Use it like FileDialog: GlassFileDialog { mode: "audio"; action: (url) => AudioFiles.read(url) }
// then open(). `action` runs when the file is chosen and returns an error text, or nothing; the
// dialog then shows "Done", closes and shows the toast (or shakes and shows the error).
Popup {
    id: dlg

    property string mode: "audio"            // audio | open | save
    property string defaultName: ""          // save: the suggested file name
    property var action: null                // function(url) -> "" or an error text
    property url selectedFile
    signal accepted()
    signal rejected()

    // ---------- canvas values ----------
    readonly property var spring: [0.34, 1.56, 0.64, 1, 1, 1]
    readonly property var ease: [0.25, 0.1, 0.25, 1, 1, 1]
    function ms(v) { return Motion.level === 0 ? 0 : v }

    readonly property bool dark: Theme.dark
    readonly property var accents: ({
        indigo: { fill: "#4f46e5", soft: "#a5a8ff", third: "#0ea5a4" },
        coral:  { fill: "#c2410c", soft: "#ff9e78", third: "#9333ea" },
        teal:   { fill: "#0f766e", soft: "#5edcc8", third: "#4f46e5" },
        plum:   { fill: "#9333ea", soft: "#d2a8ff", third: "#f97316" }
    })
    readonly property var acc: accents[Theme.accentName] || accents.indigo
    readonly property color accText: dark ? acc.soft : acc.fill
    readonly property var t: dark ? ({
        wall: "#0b0d14", glass: Qt.rgba(22/255, 24/255, 38/255, 0.46), border: Qt.rgba(1, 1, 1, 0.18), side: Qt.rgba(1, 1, 1, 0.035),
        line: Qt.rgba(1, 1, 1, 0.1), text: "#ffffff", muted: Qt.rgba(1, 1, 1, 0.72), field: Qt.rgba(1, 1, 1, 0.08), hl: Qt.rgba(1, 1, 1, 0.15),
        menu: Qt.rgba(30/255, 32/255, 48/255, 0.88), btn2: Qt.rgba(1, 1, 1, 0.1), insetTop: Qt.rgba(1, 1, 1, 0.18), insetDrop: false,
        shadow: Qt.rgba(0, 0, 0, 0.5), topLine: Qt.rgba(1, 1, 1, 0.16), warn: "#fbbf24", blobOp: 0.8,
        fillBar: Qt.rgba(79/255, 70/255, 229/255, 0.18), audio: "#5edcc8", json: "#fdba74", danger: "#f87171", done: "#34d17a", onDone: "#04140a",
        primary: "#ffffff", onPrimary: "#15132b", dropBg: Qt.rgba(15/255, 17/255, 30/255, 0.72), thumb: Qt.rgba(1, 1, 1, 0.22)
    }) : ({
        wall: "#e9e7f1", glass: Qt.rgba(1, 1, 1, 0.5), border: Qt.rgba(1, 1, 1, 0.75), side: Qt.rgba(1, 1, 1, 0.3),
        line: Qt.rgba(24/255, 24/255, 40/255, 0.08), text: "#18181b", muted: "#4b4d55", field: Qt.rgba(1, 1, 1, 0.55), hl: Qt.rgba(1, 1, 1, 0.9),
        menu: Qt.rgba(1, 1, 1, 0.92), btn2: Qt.rgba(24/255, 24/255, 40/255, 0.06), insetTop: "transparent", insetDrop: true,
        shadow: Qt.rgba(40/255, 36/255, 80/255, 0.22), topLine: Qt.rgba(1, 1, 1, 0.9), warn: "#b45309", blobOp: 0.55,
        fillBar: Qt.rgba(1, 1, 1, 0.25), audio: "#0f766e", json: "#b45309", danger: "#dc2626", done: "#15803d", onDone: "#ffffff",
        primary: acc.fill, onPrimary: "#ffffff", dropBg: Qt.rgba(1, 1, 1, 0.78), thumb: Qt.rgba(24/255, 24/255, 40/255, 0.2)
    })
    function alpha(c, a) { const k = Qt.color(c); return Qt.rgba(k.r, k.g, k.b, a) }
    readonly property var kindColor: ({ dir: accText, audio: t.audio, json: t.json, other: t.muted })
    readonly property var kindTile: ({
        dir: alpha(acc.fill, dark ? 0.3 : 0.12), audio: alpha(Qt.color("#0f766e"), dark ? 0.35 : 0.12),
        json: alpha(Qt.color("#c2620a"), dark ? 0.35 : 0.12), other: dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(24/255, 24/255, 40/255, 0.06)
    })
    // The canvas icons (24 px box).
    readonly property var glyph: ({
        dir: "M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z",
        audio: "M2 10v3M6 6v11M10 3v18M14 8v7M18 5v13M22 10v3",
        json: "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8zM14 3v5h5M10 12c-1 0-1 .6-1 1.3S9 15 8 15c1 0 1 .6 1 1.4s0 1.3 1 1.3M14 12c1 0 1 .6 1 1.3s0 1.7 1 1.7c-1 0-1 .6-1 1.4s0 1.3-1 1.3",
        other: "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8zM14 3v5h5",
        clock: "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7v5l3 2",
        desktop: "M3 4h18v12H3zM8 20h8M12 16v4",
        documents: "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8zM14 3v5h5M9 13h6M9 17h4",
        downloads: "M12 4v11M7 10l5 5 5-5M5 20h14",
        music: "M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM19 11a7 7 0 0 1-14 0M12 18v3",
        home: "M4 11l8-7 8 7v9h-5v-6H9v6H4z",
        x: "M6 6l12 12M18 6L6 18",
        back: "M15 6l-6 6 6 6",
        search: "M11 4a7 7 0 1 0 0 14a7 7 0 1 0 0-14zM20 20l-3.5-3.5",
        up: "M6 15l6-6 6 6",
        check: "M5 12.5l4.5 4.5L19 7.5",
        upload: "M12 16V4M7 9l5-5 5 5M5 20h14",
        spin: "M21 12a9 9 0 1 1-6.2-8.6",
        bang: "M12 8v5M12 16.5v.01"
    })

    // ---------- what the dialog is showing ----------
    readonly property bool isSave: mode === "save"
    readonly property var audioExt: ["mp3", "wav", "m4a", "ogg", "opus", "flac", "webm", "aac"]
    readonly property var suffixes: mode === "audio" ? audioExt : ["json"]
    property string folder: ""                // "" = Recent
    property var back: []
    property string sel: ""                   // the selected entry's path
    property string q: ""
    property bool all: false
    property bool menuOpen: false
    property string phase: "idle"             // idle | work | done
    property bool shown: false
    property bool dragging: false
    property bool editing: false
    property string pathText: ""
    property string saveName: ""
    property int gen: 0                       // a new listing: rows play their entrance again
    property double genTime: 0
    onGenChanged: genTime = Date.now()
    property var listing: []
    readonly property var suggestions: editing ? Files.complete(pathText) : []

    function kindOf(e) {
        if (e.dir) return "dir"
        const ext = e.name.indexOf(".") > 0 ? e.name.split(".").pop().toLowerCase() : ""
        if (audioExt.indexOf(ext) > -1) return "audio"
        return ext === "json" ? "json" : "other"
    }
    function fits(name) {
        const ext = name.indexOf(".") > 0 ? name.split(".").pop().toLowerCase() : ""
        return suffixes.indexOf(ext) > -1
    }
    function sizeText(e) {
        if (e.dir) return e.empty ? "—" : qsTr("Folder")
        const kb = e.size / 1024
        if (kb < 1000) return qsTr("%1 KB").arg(Math.max(1, Math.round(kb)))
        const mb = kb / 1024
        if (mb < 1000) return qsTr("%1 MB").arg(mb < 10 ? mb.toLocaleString(Qt.locale(), "f", 1).replace(/[.,]0$/, "") : Math.round(mb))
        const gb = mb / 1024
        return qsTr("%1 GB").arg(gb < 10 ? gb.toLocaleString(Qt.locale(), "f", 1).replace(/[.,]0$/, "") : Math.round(gb))
    }
    function dateText(msecs) {
        const d = new Date(msecs), n = new Date()
        const day = (x) => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime()
        const diff = Math.round((day(n) - day(d)) / 86400000)
        if (diff === 0) return qsTr("today")
        if (diff === 1) return qsTr("yesterday")
        return d.toLocaleDateString(Qt.locale(), d.getFullYear() === n.getFullYear() ? "d MMM" : "d MMM yyyy")
    }
    function reload() {
        const raw = folder === "" ? Files.recent(suffixes) : Files.entries(folder)
        listing = raw.map((e) => ({
            name: e.name, path: e.path, dir: e.dir, kind: kindOf(e), fit: e.dir || fits(e.name),
            date: folder === "" ? e.where : dateText(e.modified), extra: sizeText(e)
        }))
        gen++
    }
    readonly property var visibleRows: {
        const ql = q.trim().toLowerCase()
        return listing.filter((e) => (e.fit || all) && (!ql || e.name.toLowerCase().indexOf(ql) > -1))
    }
    readonly property int hiddenCount: all ? 0 : listing.filter((e) => !e.fit).length
    readonly property int selIndex: visibleRows.findIndex((e) => e.path === sel)
    readonly property var selItem: selIndex > -1 ? visibleRows[selIndex] : null
    function usable(e) { return e.dir || e.fit || mode === "audio" }
    readonly property bool exists: isSave && listing.some((e) => !e.dir && e.name === saveName)

    function navigate(path, push) {
        if (path === folder) return
        if (push !== false) back = back.concat([folder])
        folder = path; sel = ""; q = ""; menuOpen = false
        reload()
    }
    function goBack() {
        if (!back.length) return
        const to = back[back.length - 1]
        back = back.slice(0, -1)
        navigate(to, false)
    }
    function startFolder() {
        const r = Files.recent(suffixes)
        if (r.length) return Files.parentOf(r[0].path)
        const p = Files.places()
        for (let i = 0; i < p.length; i++) if (p[i].key === "desktop") return p[i].path
        return Files.home()
    }

    function bad(text) {
        shake.restart()
        toast.show(text, "", false)
    }
    function activate(e) {
        if (!e) return
        if (e.dir) return navigate(e.path)
        if (!usable(e)) return bad(mode === "audio" ? qsTr("That is not an audio file") : qsTr("That is not a backup"))
        if (isSave) { saveName = e.name; sel = e.path; return }
        run(e.path)
    }
    function run(path) {
        if (phase !== "idle" || !path) return
        menuOpen = false
        const url = Files.urlOf(path)
        const err = action ? (action(url) || "") : ""
        if (err) return bad(err)
        selectedFile = url
        Files.remember(path)
        phase = "work"
        runT.path = path
        runT.restart()
    }
    function primary() {
        if (phase !== "idle") return
        if (selItem && selItem.dir) return navigate(selItem.path)
        if (isSave) {
            const n = saveName.trim()
            if (!n) return
            return run((folder || Files.home()) + "/" + n.replace(/(\.json)?$/i, ".json"))
        }
        if (!selItem || !usable(selItem))
            return bad(selItem ? (mode === "audio" ? qsTr("That is not an audio file") : qsTr("That is not a backup")) : qsTr("Choose a file first"))
        run(selItem.path)
    }
    function editPath() {
        menuOpen = false
        pathText = folder === "" ? "" : Files.displayPath(folder)
        editing = true
        pathInput.forceActiveFocus()
        pathInput.selectAll()
    }
    function goPath(text) {
        const p = Files.resolve(text)
        if (Files.isDir(p)) { editing = false; list.forceActiveFocus(); return navigate(p) }
        if (Files.isFile(p)) {
            editing = false
            navigate(Files.parentOf(p))
            if (!fits(Files.nameOf(p))) all = true
            sel = p
            list.forceActiveFocus()
            return
        }
        bad(qsTr("No such folder"))
    }

    // Sequence after a choice (canvas run(): work 1.05 s, done 0.8 s, close, toast at 2.15 s).
    Timer {
        id: runT
        property string path
        interval: 1050
        onTriggered: { dlg.phase = "done"; doneT.restart() }
    }
    Timer { id: doneT; interval: 800; onTriggered: { dlg.dismiss(); toastT.restart() } }
    Timer {
        id: toastT
        interval: 300
        onTriggered: {
            const p = runT.path
            if (dlg.mode === "audio") toast.show(qsTr("File sent for recognition"), Files.nameOf(p), true)
            else if (dlg.mode === "open") toast.show(qsTr("History restored"), qsTr("The previous history is saved separately"), true)
            else toast.show(qsTr("Copy saved"), Files.displayPath(p), true)
            dlg.accepted()
        }
    }

    function dismiss() {
        shown = false
        menuOpen = false
        closeT.restart()
    }
    Timer { id: openT; interval: 16; onTriggered: { dlg.shown = true; list.forceActiveFocus() } }
    Timer { id: closeT; interval: dlg.ms(620); onTriggered: { dlg.close(); dlg.phase = "idle" } }

    // ---------- the popup itself ----------
    parent: Overlay.overlay
    x: 0
    y: 0
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    modal: true
    dim: false
    focus: true
    padding: 0
    closePolicy: Popup.NoAutoClose
    background: null
    enter: null
    exit: null
    // open() works as with FileDialog: every opening starts fresh
    onAboutToShow: {
        phase = "idle"; editing = false; menuOpen = false; dragging = false; q = ""; all = false; sel = ""; back = []
        saveName = defaultName
        folder = startFolder()
        reload()
        shown = false
    }
    onOpened: openT.restart()

    contentItem: Item {
        id: stage
        focus: true
        // Escape belongs to the dialog, not to the window's shortcuts (Settings closes on Escape)
        Keys.onShortcutOverride: (e) => { if (e.key === Qt.Key_Escape) e.accepted = true }
        Keys.onEscapePressed: {
            if (dlg.editing) { dlg.editing = false; list.forceActiveFocus() }
            else if (dlg.menuOpen) dlg.menuOpen = false
            else { dlg.dismiss(); dlg.rejected() }
        }

        // The scene behind the glass: the program, blurred, under the canvas wall and its three
        // drifting colour blobs (vtDrift 16 s, delays 0, -6, -11 s).
        Item {
            id: backdrop
            anchors.fill: parent
            opacity: dlg.shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: dlg.ms(280); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease } }

            // the window's header and page, each a still picture taken when the dialog opens
            Repeater {
                id: appShots
                model: [stage.ApplicationWindow.header, stage.ApplicationWindow.contentItem]
                delegate: MultiEffect {
                    id: shotFx
                    required property var modelData
                    readonly property point at: modelData ? modelData.mapToItem(backdrop, 0, 0) : Qt.point(0, 0)
                    function refresh() { shotSrc.scheduleUpdate() }
                    visible: !!modelData && modelData.visible && modelData.height > 0
                    x: at.x
                    y: at.y
                    width: modelData ? modelData.width : 0
                    height: modelData ? modelData.height : 0
                    blurEnabled: true
                    blurMax: 64
                    blur: 1
                    source: ShaderEffectSource {
                        id: shotSrc
                        sourceItem: shotFx.modelData || null
                        live: false
                    }
                }
            }
            Rectangle { anchors.fill: parent; color: dlg.alpha(Qt.color(dlg.t.wall), 0.86); Behavior on color { ColorAnimation { duration: 500 } } }

            NumberAnimation on drift { from: 0; to: 1; duration: 16000; loops: Animation.Infinite; running: dlg.visible && Motion.level > 0 }
            property real drift
            Blob { cx: panel.x - 80 + 210; cy: panel.y - 30 + 210; rx: 210; ry: 210; sigma: 80; tint: dlg.acc.fill; strength: dlg.t.blobOp; phase: backdrop.drift }
            Blob { cx: panel.x + 550 + 230; cy: panel.y + 200 + 200; rx: 230; ry: 200; sigma: 90; tint: dlg.acc.third; strength: dlg.t.blobOp; phase: (backdrop.drift + 0.375) % 1 }
            Blob { cx: panel.x + 300 + 180; cy: panel.y + 530 + 170; rx: 180; ry: 170; sigma: 100; tint: dlg.acc.soft; strength: dlg.t.blobOp; phase: (backdrop.drift + 0.6875) % 1 }
        }
        onVisibleChanged: if (visible) for (let i = 0; i < appShots.count; i++) if (appShots.itemAt(i)) appShots.itemAt(i).refresh()

        // ---------- shadow (0 30px 80px), drawn only outside the glass like a CSS box-shadow ----------
        Item {
            id: shadowLayer
            x: panel.x - 160; y: panel.y - 160
            width: panel.width + 320; height: panel.height + 320
            opacity: panel.opacity
            transform: [
                Scale { origin.x: 160 + 450; origin.y: 160 + 300; xScale: panel.grow * panel.fit; yScale: panel.grow * panel.fit },
                Translate { x: panel.shakeX; y: panel.lift }
            ]
            layer.enabled: true
            layer.effect: MultiEffect { maskEnabled: true; maskInverted: true; maskSource: hole; maskThresholdMin: 0.5; maskSpreadAtMin: 0.5 }
            Rectangle { id: caster; x: 160; y: 160; width: panel.width; height: panel.height; radius: 24; color: "black"; visible: false; layer.enabled: true }
            MultiEffect {
                source: caster
                x: caster.x; y: caster.y; width: caster.width; height: caster.height
                shadowEnabled: true
                shadowColor: dlg.t.shadow
                shadowVerticalOffset: 30
                shadowBlur: 1
                blurMax: 80
                autoPaddingEnabled: true
            }
        }
        Item {
            id: hole
            width: shadowLayer.width; height: shadowLayer.height
            visible: false
            layer.enabled: true
            Rectangle { x: 160; y: 160; width: panel.width; height: panel.height; radius: 24; color: "white" }
        }

        // ---------- the window (900 × 600, radius 24) ----------
        Item {
            id: panel
            readonly property real fit: Math.min(1, (stage.width - 32) / 900, (stage.height - 32) / 600)
            width: 900
            height: 600
            x: Math.round((stage.width - width) / 2)
            y: Math.round((stage.height - height) / 2)
            // closed: translateY(18px) scale(.95), opacity 0 (.28 s ease / .6 s spring)
            opacity: dlg.shown ? 1 : 0
            property real lift: dlg.shown ? 0 : 18
            property real grow: dlg.shown ? 1 : 0.95
            property real shakeX: 0
            Behavior on opacity { NumberAnimation { duration: dlg.ms(280); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease } }
            Behavior on lift { NumberAnimation { duration: dlg.ms(600); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring } }
            Behavior on grow { NumberAnimation { duration: dlg.ms(600); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring } }
            transform: [
                Scale { origin.x: 450; origin.y: 300; xScale: panel.grow * panel.fit; yScale: panel.grow * panel.fit },
                Translate { x: panel.shakeX; y: panel.lift }
            ]
            // vtShake .45 s ease: -12, 10, -6, 3, 0
            SequentialAnimation {
                id: shake
                NumberAnimation { target: panel; property: "shakeX"; to: -12; duration: dlg.ms(90); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease }
                NumberAnimation { target: panel; property: "shakeX"; to: 10; duration: dlg.ms(90); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease }
                NumberAnimation { target: panel; property: "shakeX"; to: -6; duration: dlg.ms(90); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease }
                NumberAnimation { target: panel; property: "shakeX"; to: 3; duration: dlg.ms(90); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease }
                NumberAnimation { target: panel; property: "shakeX"; to: 0; duration: dlg.ms(90); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease }
            }

            // glass: what is behind, blur(30px) saturate(170%), then the tint
            ShaderEffectSource {
                id: behind
                anchors.fill: parent
                sourceItem: backdrop
                sourceRect: Qt.rect(panel.x, panel.y, panel.width, panel.height)
                visible: false
            }
            Rectangle { id: glassMask; anchors.fill: parent; radius: 24; visible: false; layer.enabled: true }
            MultiEffect {
                anchors.fill: parent
                source: behind
                autoPaddingEnabled: false
                blurEnabled: true
                blurMax: 64
                blur: 1
                saturation: 1
                maskEnabled: true
                maskSource: glassMask
            }
            Rectangle {
                anchors.fill: parent
                radius: 24
                color: dlg.t.glass
                border.width: 1
                border.color: dlg.t.border
                Behavior on color { ColorAnimation { duration: 500 } }
                Behavior on border.color { ColorAnimation { duration: 500 } }
            }
            // inset 0 1px 0: the light along the top edge
            Rectangle { x: 18; y: 1; width: parent.width - 36; height: 1; color: dlg.t.topLine }

            DropArea {
                anchors.fill: parent
                onEntered: (d) => { d.accept(Qt.CopyAction); dlg.dragging = true }
                onExited: dlg.dragging = false
                onDropped: (d) => {
                    dlg.dragging = false
                    if (!d.hasUrls) return
                    const p = Files.pathOf(d.urls[0])
                    if (Files.isDir(p)) return dlg.bad(qsTr("This is a folder, a file is needed"))
                    if (!dlg.fits(Files.nameOf(p))) return dlg.bad(dlg.mode === "audio" ? qsTr("That is not an audio file") : qsTr("A .json file is needed"))
                    if (dlg.isSave) { dlg.saveName = Files.nameOf(p); return }
                    dlg.run(p)
                }
            }

            // ---------- header: padding 10 12 10 16, gap 10 ----------
            Item {
                id: head
                width: parent.width
                height: 51
                Image {
                    x: 16; y: 12
                    width: 26; height: 26
                    sourceSize: Qt.size(78, 78)
                    source: "image://appicon/" + Settings.accent
                    smooth: true
                }
                Text {
                    x: 52
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -0.5
                    width: parent.width - 52 - 52
                    elide: Text.ElideRight
                    text: dlg.mode === "audio" ? qsTr("Choose an audio file") : dlg.mode === "open" ? qsTr("Restore history from a copy") : qsTr("Save a copy of the history")
                    color: dlg.t.text
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                GButton {
                    x: parent.width - 12 - 30; y: 10
                    width: 30; height: 30
                    radius: 10
                    fill: dlg.t.btn2
                    Accessible.name: qsTr("Close")
                    onClicked: { dlg.dismiss(); dlg.rejected() }
                    Glyph { anchors.centerIn: parent; size: 15; sw: 2.2; d: dlg.glyph.x; tint: dlg.t.text }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: dlg.t.line }
            }

            // ---------- side: 196 px, padding 12 10, gap 2 ----------
            Rectangle {
                id: side
                y: head.height
                width: 196
                height: parent.height - head.height - foot.height
                color: dlg.t.side
                Behavior on color { ColorAnimation { duration: 500 } }
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: dlg.t.line }
                Column {
                    x: 10; y: 12
                    width: parent.width - 20
                    spacing: 2
                    Text {
                        leftPadding: 10; topPadding: 2; bottomPadding: 4
                        text: qsTr("Places").toUpperCase()
                        color: dlg.t.muted
                        font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 0.66
                    }
                    Repeater {
                        model: {
                            const out = [{ key: "recent", path: "", label: qsTr("Recent") }]
                            const names = { desktop: qsTr("Desktop"), documents: qsTr("Documents"), downloads: qsTr("Downloads"), music: qsTr("Music") }
                            Files.places().forEach((p) => out.push({ key: p.key, path: p.path, label: p.key === "home" ? Files.nameOf(p.path) : names[p.key] }))
                            return out
                        }
                        delegate: GButton {
                            id: placeBtn
                            required property var modelData
                            readonly property bool on: modelData.key === "recent" ? dlg.folder === "" : (dlg.folder !== "" && (dlg.folder === modelData.path || (modelData.key !== "home" && dlg.folder.indexOf(modelData.path + "/") === 0)))
                            width: parent.width
                            height: 36
                            radius: 10
                            fill: on ? dlg.t.hl : "transparent"
                            insetTop: on ? dlg.t.insetTop : "transparent"
                            dropShadow: on && dlg.t.insetDrop
                            Accessible.name: modelData.label
                            onClicked: dlg.navigate(modelData.path)
                            Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; size: 17; sw: 1.8; d: dlg.glyph[placeBtn.modelData.key === "recent" ? "clock" : placeBtn.modelData.key]; tint: placeBtn.on ? dlg.accText : dlg.t.muted }
                            Text {
                                x: 37; anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 47; elide: Text.ElideRight
                                text: placeBtn.modelData.label
                                color: dlg.t.text
                                font.pixelSize: 14
                                font.weight: placeBtn.on ? Font.DemiBold : Font.Medium
                            }
                        }
                    }
                }
            }

            // ---------- main ----------
            Item {
                id: main
                x: side.width
                y: head.height
                width: parent.width - side.width
                height: side.height

                // toolbar: padding 10 14, gap 8
                Item {
                    id: bar
                    width: parent.width
                    height: 53
                    z: 3
                    GButton {
                        id: backBtn
                        x: 14; y: 10
                        width: 32; height: 32
                        radius: 9
                        fill: dlg.t.btn2
                        opacity: dlg.back.length ? 1 : 0.4
                        Accessible.name: qsTr("Back")
                        onClicked: dlg.goBack()
                        Glyph { anchors.centerIn: parent; size: 15; sw: 2; d: dlg.glyph.back; tint: dlg.t.text }
                    }
                    // the path: buttons; a click on the empty part or on the current folder makes it a text field
                    Item {
                        id: pathBox
                        x: backBtn.x + backBtn.width + 8
                        y: 10
                        width: search.x - 8 - x
                        height: 32
                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: dlg.t.field
                            visible: !dlg.editing
                            clip: true
                            Row {
                                id: crumbRow
                                x: 5
                                height: parent.height
                                spacing: 2
                                Repeater {
                                    model: dlg.folder === "" ? [{ label: qsTr("Recent"), path: "" }] : Files.crumbs(dlg.folder)
                                    delegate: Row {
                                        id: crumb
                                        required property var modelData
                                        required property int index
                                        readonly property bool last: index === (dlg.folder === "" ? 0 : Files.crumbs(dlg.folder).length - 1)
                                        height: 32
                                        spacing: 2
                                        Text {
                                            visible: crumb.index > 0
                                            width: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            horizontalAlignment: Text.AlignHCenter
                                            text: "›"
                                            color: dlg.t.muted
                                            font.pixelSize: 13
                                        }
                                        GButton {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: crumbText.implicitWidth + 18
                                            height: crumbText.implicitHeight + 6
                                            radius: 6
                                            fill: crumb.last ? dlg.t.hl : "transparent"
                                            ToolTip.visible: hovered
                                            ToolTip.delay: 600
                                            ToolTip.text: crumb.last ? qsTr("Type a path") : Files.displayPath(crumb.modelData.path)
                                            onClicked: crumb.last ? dlg.editPath() : dlg.navigate(crumb.modelData.path)
                                            Text {
                                                id: crumbText
                                                anchors.centerIn: parent
                                                text: crumb.modelData.label
                                                color: crumb.last ? dlg.t.text : dlg.t.muted
                                                font.pixelSize: 13
                                                font.weight: crumb.last ? Font.DemiBold : Font.Normal
                                            }
                                        }
                                    }
                                }
                            }
                            MouseArea {
                                x: crumbRow.x + crumbRow.width
                                width: Math.max(24, parent.width - x)
                                height: parent.height
                                cursorShape: Qt.IBeamCursor
                                onClicked: dlg.editPath()
                                Accessible.role: Accessible.Button
                                Accessible.name: qsTr("Type a path")
                            }
                        }
                        TextField {
                            id: pathInput
                            anchors.fill: parent
                            visible: dlg.editing
                            text: dlg.pathText
                            onTextEdited: dlg.pathText = text
                            placeholderText: Files.displayPath(Files.home())
                            placeholderTextColor: dlg.alpha(dlg.t.muted, 0.75)
                            leftPadding: 10; rightPadding: 10; topPadding: 0; bottomPadding: 0
                            verticalAlignment: TextInput.AlignVCenter
                            color: dlg.t.text
                            selectionColor: dlg.alpha(dlg.acc.fill, 0.45)
                            selectedTextColor: dlg.t.text
                            font.pixelSize: 13
                            Accessible.name: qsTr("Path to a folder")
                            background: Rectangle {
                                radius: 9
                                color: dlg.t.field
                                border.width: 1.5
                                border.color: dlg.accText
                            }
                            onActiveFocusChanged: if (!activeFocus && dlg.editing) dlg.editing = false
                            Keys.onReturnPressed: dlg.goPath(text)
                            Keys.onEnterPressed: dlg.goPath(text)
                            Keys.onEscapePressed: { dlg.editing = false; list.forceActiveFocus() }
                            Keys.onTabPressed: if (dlg.suggestions.length) { dlg.pathText = dlg.suggestions[0] + "/"; text = dlg.pathText }
                        }
                        // folders the typed path can go on with (top 38, padding 5, radius 12)
                        Rectangle {
                            id: sugBox
                            readonly property bool on: dlg.editing && dlg.suggestions.length > 0
                            y: 38
                            width: parent.width
                            height: sugCol.implicitHeight + 10
                            radius: 12
                            color: dlg.t.menu
                            border.width: 1
                            border.color: dlg.t.border
                            transformOrigin: Item.TopLeft
                            opacity: on ? 1 : 0
                            visible: opacity > 0
                            property real lift: on ? 0 : -6
                            property real grow: on ? 1 : 0.97
                            Behavior on opacity { NumberAnimation { duration: dlg.ms(180); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease } }
                            Behavior on lift { NumberAnimation { duration: dlg.ms(400); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring } }
                            Behavior on grow { NumberAnimation { duration: dlg.ms(400); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring } }
                            transform: [
                                Scale { origin.x: sugBox.width * 0.3; origin.y: 0; xScale: sugBox.grow; yScale: sugBox.grow },
                                Translate { y: sugBox.lift }
                            ]
                            layer.enabled: on
                            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: dlg.t.shadow; shadowVerticalOffset: 30; shadowBlur: 1; blurMax: 80 }
                            Accessible.role: Accessible.List
                            Accessible.name: qsTr("Matching folders")
                            Column {
                                id: sugCol
                                x: 5; y: 5
                                width: parent.width - 10
                                Repeater {
                                    id: sugList
                                    model: dlg.suggestions
                                    delegate: GButton {
                                        required property string modelData
                                        width: sugCol.width
                                        height: 34
                                        radius: 8
                                        fill: "transparent"
                                        focusPolicy: Qt.NoFocus
                                        onPressed: dlg.goPath(modelData)
                                        Glyph { x: 9; anchors.verticalCenter: parent.verticalCenter; size: 15; sw: 1.9; d: dlg.glyph.dir; tint: dlg.accText }
                                        Text {
                                            x: 33; anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width - 42
                                            elide: Text.ElideMiddle
                                            text: parent.modelData
                                            color: dlg.t.text
                                            font.pixelSize: 13
                                        }
                                    }
                                }
                            }
                        }
                    }
                    // search: 210 × 32, padding 0 10, gap 8
                    Rectangle {
                        id: search
                        x: parent.width - 14 - width
                        y: 10
                        width: 210; height: 32
                        radius: 9
                        color: dlg.t.field
                        Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; size: 14; sw: 2; d: dlg.glyph.search; tint: dlg.t.muted }
                        TextField {
                            x: 32
                            width: parent.width - 42
                            height: parent.height
                            leftPadding: 0; rightPadding: 0; topPadding: 0; bottomPadding: 0
                            verticalAlignment: TextInput.AlignVCenter
                            text: dlg.q
                            onTextEdited: { dlg.q = text; dlg.sel = "" }
                            placeholderText: qsTr("Search in the folder")
                            placeholderTextColor: dlg.alpha(dlg.t.muted, 0.75)
                            color: dlg.t.text
                            selectionColor: dlg.alpha(dlg.acc.fill, 0.45)
                            selectedTextColor: dlg.t.text
                            font.pixelSize: 13
                            background: null
                            Accessible.name: qsTr("Search in the folder")
                        }
                    }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: dlg.t.line }
                }

                // column heads: padding 9 34 5 24, columns 1fr 150 80, gap 12
                Item {
                    id: cols
                    y: bar.height
                    width: parent.width
                    height: 29
                    readonly property real nameW: width - 24 - 34 - 150 - 80 - 24
                    Text { x: 24; y: 9; text: qsTr("Name"); color: dlg.t.muted; font.pixelSize: 12; font.weight: Font.Medium }
                    Text { x: 24 + cols.nameW + 12; y: 9; width: 150; horizontalAlignment: Text.AlignHCenter; text: dlg.folder === "" ? qsTr("Folder") : qsTr("Modified"); color: dlg.t.muted; font.pixelSize: 12; font.weight: Font.Medium }
                    Text { x: 24 + cols.nameW + 12 + 150 + 12; y: 9; width: 80; horizontalAlignment: Text.AlignHCenter; text: qsTr("Size"); color: dlg.t.muted; font.pixelSize: 12; font.weight: Font.Medium }
                }

                // the selection: slides between rows (top .5 s spring); under the list, scrolled with it
                Item {
                    x: list.x
                    y: list.y
                    width: list.width
                    height: list.height
                    clip: true
                        Rectangle {
                            id: hl
                            z: 0
                            width: list.width
                            height: 44
                            radius: 12
                            property real slot: Math.max(0, dlg.selIndex) * 46
                            y: slot - list.contentY
                            opacity: dlg.selIndex > -1 ? 1 : 0
                            color: dlg.t.hl
                            border.width: 1.5
                            border.color: dlg.alpha(dlg.acc.fill, dlg.dark ? 0.9 : 0.7)
                            Behavior on slot { NumberAnimation { duration: dlg.ms(500); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring } }
                            Behavior on opacity { NumberAnimation { duration: dlg.ms(200); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease } }
                            Rectangle { x: 10; y: 1.5; width: parent.width - 20; height: 1; color: dlg.t.insetTop; visible: !dlg.t.insetDrop }
                        }
                }

                // the list: padding 2 14 10, 6 px scroll bar gutter at the right edge
                ListView {
                    id: list
                    x: 14
                    y: cols.y + cols.height + 2
                    width: parent.width - 14 - 14 - 6
                    height: parent.height - y
                    clip: true
                    spacing: 2
                    bottomMargin: 10
                    boundsBehavior: Flickable.StopAtBounds
                    model: dlg.visibleRows
                    focus: true
                    activeFocusOnTab: true
                    keyNavigationEnabled: false
                    Accessible.role: Accessible.List
                    Accessible.name: qsTr("Files")
                    Keys.onPressed: (e) => {
                        const rows = dlg.visibleRows
                        if (e.key === Qt.Key_Down || e.key === Qt.Key_Up) {
                            e.accepted = true
                            if (!rows.length) return
                            const d = e.key === Qt.Key_Down ? 1 : -1
                            const i = dlg.selIndex < 0 ? (d > 0 ? 0 : rows.length - 1) : Math.max(0, Math.min(rows.length - 1, dlg.selIndex + d))
                            dlg.sel = rows[i].path
                            list.positionViewAtIndex(i, ListView.Contain)
                        } else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && dlg.selItem) {
                            e.accepted = true
                            dlg.activate(dlg.selItem)
                        } else if (e.key === Qt.Key_Backspace) {
                            e.accepted = true
                            dlg.goBack()
                        }
                    }

                    delegate: AbstractButton {
                        id: row
                        required property var modelData
                        required property int index
                        z: 1
                        width: list.width
                        height: 44
                        hoverEnabled: true
                        focusPolicy: Qt.NoFocus
                        Accessible.name: modelData.name
                        Accessible.role: Accessible.ListItem
                        onClicked: { dlg.sel = modelData.path; dlg.menuOpen = false; if (dlg.isSave && modelData.kind === "json") dlg.saveName = modelData.name; list.forceActiveFocus() }
                        onDoubleClicked: dlg.activate(modelData)
                        background: null
                        // entrance: opacity .35 s ease and translateY(12px) .6 s spring, 35 ms apart
                        readonly property real restOpacity: dlg.usable(modelData) ? 1 : 0.45
                        property real enter: 0
                        opacity: enter * restOpacity
                        transform: Translate { y: (1 - row.enterY) * 12 }
                        property real enterY: 0
                        // only a new listing plays it (typing in the search does not)
                        Component.onCompleted: {
                            if (Date.now() - dlg.genTime < 150) rowIn.start()
                            else { enter = 1; enterY = 1 }
                        }
                        SequentialAnimation {
                            id: rowIn
                            PauseAnimation { duration: dlg.ms(Math.min(row.index, 20) * 35) }
                            ParallelAnimation {
                                NumberAnimation { target: row; property: "enter"; from: 0; to: 1; duration: dlg.ms(350); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease }
                                NumberAnimation { target: row; property: "enterY"; from: 0; to: 1; duration: dlg.ms(600); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring }
                            }
                        }
                        contentItem: Item {
                            Rectangle {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: 30; height: 30
                                radius: 9
                                color: dlg.kindTile[row.modelData.kind]
                                Glyph { anchors.centerIn: parent; size: 17; sw: 1.9; d: dlg.glyph[row.modelData.kind]; tint: dlg.kindColor[row.modelData.kind] }
                            }
                            Text {
                                x: 51
                                anchors.verticalCenter: parent.verticalCenter
                                width: row.width - 10 - 14 - 150 - 80 - 24 - 41
                                elide: Text.ElideRight
                                text: row.modelData.name
                                color: dlg.t.text
                                font.pixelSize: 14
                                font.weight: Font.Medium
                            }
                            Text {
                                x: row.width - 14 - 80 - 12 - 150
                                width: 150
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: row.modelData.date
                                color: dlg.t.muted
                                font.pixelSize: 13
                            }
                            Text {
                                x: row.width - 14 - 80
                                width: 80
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignHCenter
                                text: row.modelData.extra
                                color: dlg.t.muted
                                font.pixelSize: 13
                            }
                        }
                    }

                    footer: Item {
                        width: list.width
                        height: dlg.visibleRows.length === 0 ? emptyBox.height + (dlg.hiddenCount > 0 ? 40 : 0) : (dlg.hiddenCount > 0 ? 40 : 0)
                        // nothing to show: padding 56 20, gap 10, 56 px tile
                        Column {
                            id: emptyBox
                            visible: dlg.visibleRows.length === 0
                            width: parent.width
                            topPadding: 56 - 2
                            bottomPadding: 56
                            spacing: 10
                            property real enter: 0
                            opacity: enter
                            transform: [
                                Translate { y: (1 - emptyBox.enter) * 10 },
                                Scale { origin.x: emptyBox.width / 2; origin.y: emptyBox.height / 2; xScale: 0.96 + 0.04 * emptyBox.enter; yScale: xScale }
                            ]
                            Connections {
                                target: dlg
                                function onGenChanged() { emptyIn.restart() }
                            }
                            NumberAnimation { id: emptyIn; target: emptyBox; property: "enter"; from: 0; to: 1; duration: dlg.ms(600); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring }
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 56; height: 56
                                radius: 18
                                color: dlg.t.field
                                Glyph { anchors.centerIn: parent; size: 26; sw: 1.7; d: dlg.glyph.dir; tint: dlg.t.muted }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: dlg.q.trim() ? qsTr("Nothing found") : dlg.hiddenCount > 0 ? qsTr("No suitable files here") : qsTr("The folder is empty")
                                color: dlg.t.text
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                        }
                        GButton {
                            visible: dlg.hiddenCount > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: (emptyBox.visible ? emptyBox.height : 0) + 8
                            width: showAllText.implicitWidth + 24
                            height: 32
                            radius: 9
                            fill: "transparent"
                            onClicked: { dlg.all = true; dlg.gen++ ; dlg.listing = dlg.listing.slice() }
                            Text { id: showAllText; anchors.centerIn: parent; text: qsTr("Show other files"); color: dlg.accText; font.pixelSize: 13; font.weight: Font.DemiBold }
                        }
                    }

                    ScrollBar.vertical: ScrollBar {
                        id: vbar
                        parent: main
                        x: main.width - 6
                        y: list.y
                        height: list.height
                        width: 6
                        padding: 0
                        policy: list.contentHeight > list.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                        contentItem: Rectangle { implicitWidth: 6; radius: 3; color: dlg.t.thumb }
                        background: Item {}
                    }
                }
            }

            // ---------- footer: padding 13 16, gap 10 ----------
            Item {
                id: foot
                y: parent.height - height
                width: parent.width
                height: 69
                z: 4
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: -1
                        fillColor: dlg.t.side
                        startX: 0; startY: 0
                        PathLine { x: foot.width; y: 0 }
                        PathLine { x: foot.width; y: foot.height - 24 }
                        PathArc { x: foot.width - 24; y: foot.height; radiusX: 24; radiusY: 24 }
                        PathLine { x: 24; y: foot.height }
                        PathArc { x: 0; y: foot.height - 24; radiusX: 24; radiusY: 24 }
                        PathLine { x: 0; y: 0 }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: dlg.t.line }

                // the chosen file: icon tile 26, one line of text (h 42, padding 0 12 0 8, radius 12)
                Rectangle {
                    id: field
                    x: 16; y: 14
                    width: chip.x - 10 - x
                    height: 42
                    radius: 12
                    color: dlg.t.field
                    border.width: 1
                    border.color: dlg.exists ? dlg.t.warn : "transparent"
                    Behavior on border.color { ColorAnimation { duration: dlg.ms(300) } }
                    readonly property string kind: dlg.isSave ? "json" : dlg.selItem ? dlg.selItem.kind : "other"
                    Rectangle {
                        id: fTile
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 26; height: 26
                        radius: 8
                        color: dlg.isSave || dlg.selItem ? dlg.kindTile[field.kind] : "transparent"
                        Behavior on color { ColorAnimation { duration: dlg.ms(250) } }
                        Glyph { anchors.centerIn: parent; size: 15; sw: 1.9; d: dlg.glyph[field.kind]; tint: dlg.isSave || dlg.selItem ? dlg.kindColor[field.kind] : dlg.t.muted }
                    }
                    Text {
                        visible: !dlg.isSave
                        x: 44
                        width: parent.width - 44 - 12 - (warnText.visible ? warnText.width + 10 : 0)
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideMiddle
                        text: dlg.selItem ? dlg.selItem.name : qsTr("No file chosen")
                        color: dlg.t.text
                        opacity: dlg.selItem ? 1 : 0.5
                        font.pixelSize: 14
                        font.weight: Font.Medium
                    }
                    TextField {
                        id: nameField
                        visible: dlg.isSave
                        x: 44
                        width: parent.width - 44 - 12 - (warnText.visible ? warnText.width + 10 : 0)
                        height: parent.height - 2
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: 0; rightPadding: 0; topPadding: 0; bottomPadding: 0
                        verticalAlignment: TextInput.AlignVCenter
                        text: dlg.saveName
                        onTextEdited: dlg.saveName = text
                        // like a browser field: the start of a long name shows while not typing
                        onTextChanged: if (!activeFocus) cursorPosition = 0
                        onActiveFocusChanged: if (!activeFocus) cursorPosition = 0
                        color: dlg.t.text
                        selectionColor: dlg.alpha(dlg.acc.fill, 0.45)
                        selectedTextColor: dlg.t.text
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        background: null
                        Accessible.name: qsTr("File name")
                        Keys.onReturnPressed: dlg.primary()
                        Keys.onEnterPressed: dlg.primary()
                    }
                    Text {
                        id: warnText
                        visible: dlg.exists
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("The file will be replaced")
                        color: dlg.t.warn
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                }

                // file type chip and its menu (opens upward, 300 px)
                GButton {
                    id: chip
                    x: cancelBtn.x - 10 - width
                    y: 14
                    width: chipRow.implicitWidth + 24
                    height: 42
                    radius: 12
                    fill: dlg.t.field
                    strokeColor: dlg.t.border
                    Accessible.role: Accessible.ButtonMenu
                    Accessible.name: qsTr("File types")
                    onClicked: dlg.menuOpen = !dlg.menuOpen
                    Row {
                        id: chipRow
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: dlg.all ? dlg.t.muted : dlg.mode === "audio" ? dlg.t.audio : dlg.t.json }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: dlg.all ? qsTr("All files") : dlg.mode === "audio" ? qsTr("Audio") : qsTr("Backup (.json)")
                            color: dlg.t.text
                            font.pixelSize: 13
                        }
                        Glyph {
                            anchors.verticalCenter: parent.verticalCenter
                            size: 14; sw: 2; d: dlg.glyph.up; tint: dlg.t.text
                            rotation: dlg.menuOpen ? 180 : 0
                            Behavior on rotation { NumberAnimation { duration: dlg.ms(450); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring } }
                        }
                    }
                }
                Rectangle {
                    id: menu
                    x: chip.x
                    y: chip.y - 8 - height
                    width: 300
                    height: menuCol.implicitHeight + 12
                    radius: 14
                    color: dlg.t.menu
                    border.width: 1
                    border.color: dlg.t.border
                    opacity: dlg.menuOpen ? 1 : 0
                    visible: opacity > 0
                    property real lift: dlg.menuOpen ? 0 : 10
                    property real grow: dlg.menuOpen ? 1 : 0.9
                    Behavior on opacity { NumberAnimation { duration: dlg.ms(200); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease } }
                    Behavior on lift { NumberAnimation { duration: dlg.ms(450); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring } }
                    Behavior on grow { NumberAnimation { duration: dlg.ms(450); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring } }
                    transform: [
                        Scale { origin.x: menu.width * 0.2; origin.y: menu.height; xScale: menu.grow; yScale: menu.grow },
                        Translate { y: menu.lift }
                    ]
                    layer.enabled: visible
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: dlg.t.shadow; shadowVerticalOffset: 30; shadowBlur: 1; blurMax: 80 }
                    Accessible.role: Accessible.PopupMenu
                    Column {
                        id: menuCol
                        x: 6; y: 6
                        width: parent.width - 12
                        Repeater {
                            model: [{ all: false, label: dlg.mode === "audio" ? qsTr("Audio") : qsTr("Backup (.json)") }, { all: true, label: qsTr("All files") }]
                            delegate: GButton {
                                id: opt
                                required property var modelData
                                readonly property bool on: dlg.all === modelData.all
                                width: menuCol.width
                                height: 40
                                radius: 10
                                fill: on ? dlg.t.field : "transparent"
                                Accessible.role: Accessible.RadioButton
                                Accessible.checked: on
                                Accessible.name: modelData.label
                                onClicked: { dlg.all = opt.modelData.all; dlg.menuOpen = false; dlg.sel = ""; dlg.listing = dlg.listing.slice(); dlg.gen++ }
                                Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; size: 16; sw: 2.4; d: dlg.glyph.check; tint: dlg.accText; opacity: opt.on ? 1 : 0 }
                                Text { x: 36; anchors.verticalCenter: parent.verticalCenter; text: opt.modelData.label; color: dlg.t.text; font.pixelSize: 13 }
                            }
                        }
                    }
                }

                GButton {
                    id: cancelBtn
                    x: primaryBtn.x - 10 - width
                    y: 14
                    width: cancelText.implicitWidth + 36
                    height: 42
                    radius: 12
                    fill: dlg.t.btn2
                    onClicked: { dlg.dismiss(); dlg.rejected() }
                    Text { id: cancelText; anchors.centerIn: parent; text: qsTr("Cancel"); color: dlg.t.text; font.pixelSize: 14; font.weight: Font.Medium }
                }

                // main button: min 168 × 42, radius 12, shadow 0 8px 22px rgba(0,0,0,.22)
                GButton {
                    id: primaryBtn
                    readonly property bool off: dlg.phase === "idle" && !(dlg.selItem && dlg.selItem.dir) && (dlg.isSave ? !dlg.saveName.trim() : (!dlg.selItem || !dlg.usable(dlg.selItem)))
                    x: parent.width - 16 - width
                    y: 14
                    width: Math.max(168, pRow.implicitWidth + 40)
                    height: 42
                    radius: 12
                    fill: dlg.phase === "done" ? dlg.t.done : dlg.t.primary
                    opacity: off ? 0.5 : 1
                    castShadow: true
                    Accessible.name: pText.text
                    onClicked: dlg.primary()
                    // work: a light fills the button left to right (1 s, cubic-bezier(.4,0,.2,1))
                    Item {
                        width: parent.width * fillP
                        height: parent.height
                        clip: true
                        visible: dlg.phase === "work"
                        property real fillP
                        NumberAnimation on fillP { running: dlg.phase === "work"; from: 0; to: 1; duration: dlg.ms(1000); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.4, 0, 0.2, 1, 1, 1] }
                        Rectangle { width: primaryBtn.width; height: primaryBtn.height; radius: 12; color: dlg.t.fillBar }
                    }
                    Row {
                        id: pRow
                        anchors.centerIn: parent
                        spacing: 8
                        Glyph {
                            visible: dlg.phase === "work"
                            anchors.verticalCenter: parent.verticalCenter
                            size: 16; sw: 2.4; d: dlg.glyph.spin; tint: pText.color
                            RotationAnimator on rotation { running: dlg.phase === "work"; from: 0; to: 360; duration: 800; loops: Animation.Infinite }
                        }
                        // done: the tick draws itself (.45 s ease-out)
                        Item {
                            visible: dlg.phase === "done"
                            anchors.verticalCenter: parent.verticalCenter
                            width: 17; height: 17
                            clip: true
                            Item {
                                width: 17 * reveal; height: 17
                                clip: true
                                property real reveal
                                NumberAnimation on reveal { running: dlg.phase === "done"; from: 0; to: 1; duration: dlg.ms(450); easing.type: Easing.BezierSpline; easing.bezierCurve: [0, 0, 0.58, 1, 1, 1] }
                                Glyph { size: 17; sw: 2.6; d: dlg.glyph.check; tint: pText.color }
                            }
                        }
                        Text {
                            id: pText
                            anchors.verticalCenter: parent.verticalCenter
                            text: dlg.phase === "work" ? (dlg.mode === "audio" ? qsTr("Recognizing…") : dlg.mode === "open" ? qsTr("Restoring…") : qsTr("Saving…"))
                                : dlg.phase === "done" ? qsTr("Done")
                                : dlg.selItem && dlg.selItem.dir ? qsTr("Open folder")
                                : dlg.isSave ? (dlg.exists ? qsTr("Replace") : qsTr("Save"))
                                : dlg.mode === "audio" ? qsTr("Recognize") : qsTr("Restore")
                            color: dlg.phase === "done" ? dlg.t.onDone : dlg.t.onPrimary
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }

            // ---------- a file dragged over the window ----------
            Item {
                anchors.fill: parent
                z: 10
                opacity: dlg.dragging ? 1 : 0
                visible: opacity > 0
                property real grow: dlg.dragging ? 1 : 0.97
                scale: grow
                Behavior on opacity { NumberAnimation { duration: dlg.ms(200); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease } }
                Behavior on grow { NumberAnimation { duration: dlg.ms(500); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring } }
                Rectangle { anchors.fill: parent; radius: 24; color: dlg.t.dropBg }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: dlg.accText
                        strokeWidth: 2
                        strokeStyle: ShapePath.DashLine
                        dashPattern: [3, 3]
                        fillColor: "transparent"
                        PathRectangle { x: 1; y: 1; width: panel.width - 2; height: panel.height - 2; radius: 23 }
                    }
                }
                Column {
                    anchors.centerIn: parent
                    spacing: 10
                    Glyph {
                        anchors.horizontalCenter: parent.horizontalCenter
                        size: 40; sw: 1.8; d: dlg.glyph.upload; tint: dlg.accText
                        SequentialAnimation on opacity {
                            running: dlg.dragging && Motion.level > 0
                            loops: Animation.Infinite
                            NumberAnimation { from: 0.6; to: 1; duration: 550; easing.type: Easing.InOutQuad }
                            NumberAnimation { from: 1; to: 0.6; duration: 550; easing.type: Easing.InOutQuad }
                        }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: dlg.mode === "audio" ? qsTr("Release to recognize") : dlg.isSave ? qsTr("Release to take the file name") : qsTr("Release to restore")
                        color: dlg.t.text
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                    }
                }
            }
        }

        // a click outside the open menu closes it
        TapHandler {
            enabled: dlg.menuOpen
            onTapped: dlg.menuOpen = false
        }
    }

    // ---------- toast: bottom 26, min 340, padding 12 18 12 12, radius 16 ----------
    property var toast: Popup {
        id: toastPop
        parent: Overlay.overlay
        modal: false
        focus: false
        closePolicy: Popup.NoAutoClose
        padding: 0
        background: null
        enter: null
        exit: null
        x: Math.round(((parent ? parent.width : 0) - width) / 2)
        y: (parent ? parent.height : 0) - 26 - height
        width: Math.max(340, toastRow.implicitWidth + 30)
        height: 58
        property string title
        property string sub
        property bool ok: true
        property bool on: false
        function show(title, sub, ok) {
            toastPop.title = title; toastPop.sub = sub; toastPop.ok = ok
            open()
            on = true
            toastHide.restart()
        }
        Timer { id: toastHide; interval: 3400; onTriggered: { toastPop.on = false; toastGone.restart() } }
        Timer { id: toastGone; interval: dlg.ms(620); onTriggered: toastPop.close() }
        contentItem: Rectangle {
            id: toastCard
            radius: 16
            color: dlg.t.menu
            border.width: 1
            border.color: dlg.t.border
            opacity: toastPop.on ? 1 : 0
            property real lift: toastPop.on ? 0 : 30
            property real grow: toastPop.on ? 1 : 0.95
            Behavior on opacity { NumberAnimation { duration: dlg.ms(300); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.ease } }
            Behavior on lift { NumberAnimation { duration: dlg.ms(600); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring } }
            Behavior on grow { NumberAnimation { duration: dlg.ms(600); easing.type: Easing.BezierSpline; easing.bezierCurve: dlg.spring } }
            transform: [
                Scale { origin.x: toastPop.width / 2; origin.y: toastPop.height / 2; xScale: toastCard.grow; yScale: toastCard.grow },
                Translate { y: toastCard.lift }
            ]
            layer.enabled: true
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: dlg.t.shadow; shadowVerticalOffset: 30; shadowBlur: 1; blurMax: 80 }
            Accessible.role: Accessible.AlertMessage
            Accessible.name: toastPop.title
            Row {
                id: toastRow
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12
                Rectangle {
                    width: 34; height: 34
                    radius: 11
                    color: toastPop.ok ? dlg.t.done : dlg.t.danger
                    Glyph { anchors.centerIn: parent; size: 18; sw: 2.4; d: toastPop.ok ? dlg.glyph.check : dlg.glyph.bang; tint: "#ffffff" }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    Text { text: toastPop.title; color: dlg.t.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Text { visible: text.length > 0; text: toastPop.sub; width: Math.min(implicitWidth, 380); elide: Text.ElideMiddle; color: dlg.t.muted; font.pointSize: 9.375 }  // 12.5 px
                }
            }
        }
    }

    // ---------- pieces ----------
    // A canvas icon: an SVG path in a 24 px box, stroked like the canvas (round caps and joins).
    component Glyph: Shape {
        id: g
        property string d
        property color tint: "white"
        property real sw: 2
        property real size: 17
        width: size
        height: size
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: g.tint
            strokeWidth: g.sw * g.size / 24
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            scale: Qt.size(g.size / 24, g.size / 24)
            PathSvg { path: g.d }
        }
    }

    // Every canvas button (.vt-b): press scale .95 (.35 s spring), background .25 s, focus ring.
    component GButton: AbstractButton {
        id: b
        property color fill: "transparent"
        property real radius: 10
        property color strokeColor: "transparent"
        property color insetTop: "transparent"
        property bool dropShadow: false
        property bool castShadow: false
        hoverEnabled: true
        focusPolicy: Qt.TabFocus
        scale: pressed ? 0.95 : 1
        Behavior on scale { enabled: Motion.level > 0; NumberAnimation { duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.34, 1.56, 0.64, 1, 1, 1] } }
        Behavior on opacity { NumberAnimation { duration: Motion.level > 0 ? 250 : 0 } }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Item {
            readonly property bool shadowed: b.dropShadow || b.castShadow
            // box-shadow 0 8px 22px rgba(0,0,0,.22) (main button) / 0 1px 3px rgba(24,24,40,.1) (light places)
            Rectangle { id: shade; anchors.fill: parent; radius: b.radius; color: "black"; visible: false; layer.enabled: parent.shadowed }
            MultiEffect {
                anchors.fill: parent
                visible: parent.shadowed
                source: shade
                opacity: b.fill.a
                shadowEnabled: true
                shadowColor: b.castShadow ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(24/255, 24/255, 40/255, 0.1)
                shadowVerticalOffset: b.castShadow ? 8 : 1
                shadowBlur: b.castShadow ? 0.7 : 0.2
                blurMax: b.castShadow ? 32 : 6
            }
            Rectangle {
                anchors.fill: parent
                radius: b.radius
                color: b.fill
                border.width: b.strokeColor.a > 0 ? 1 : 0
                border.color: b.strokeColor
                Behavior on color { ColorAnimation { duration: Motion.level > 0 ? 250 : 0 } }
            }
            // inset 0 1px 0: light along the top
            Rectangle { x: b.radius * 0.7; y: 1; width: parent.width - b.radius * 1.4; height: 1; color: b.insetTop; visible: b.insetTop.a > 0 }
            // :focus-visible { outline: 2px solid currentColor; outline-offset: 2px }
            Rectangle {
                anchors.fill: parent
                anchors.margins: -4
                radius: b.radius + 4
                color: "transparent"
                border.width: 2
                border.color: Theme.dark ? "#ffffff" : "#18181b"
                visible: b.visualFocus
            }
        }
    }

    // A colour blob of the canvas wall: an ellipse under CSS blur(sigma), drawn as the Gaussian
    // falloff of a disc (0.5 · erfc((r − R) / (σ√2))) in a radial gradient.
    component Blob: Shape {
        id: blob
        property real cx
        property real cy
        property real rx
        property real ry
        property real sigma
        property color tint
        property real strength: 0.8
        property real phase: 0
        readonly property real ext: rx + 3 * sigma
        // vtDrift: 0 → 50 % translate(46px, -34px) scale(1.1) → 100 %, ease-in-out each half
        readonly property real k: { const p = phase < 0.5 ? phase * 2 : (1 - phase) * 2; return (1 - Math.cos(Math.PI * p)) / 2 }
        function a(i) {
            const r = i / 8 * ext
            const x = (r - rx) / (sigma * Math.SQRT2)
            // erf, Abramowitz–Stegun 7.1.26
            const s = x < 0 ? -1 : 1, z = Math.abs(x), tt = 1 / (1 + 0.3275911 * z)
            const erf = s * (1 - (((((1.061405429 * tt - 1.453152027) * tt) + 1.421413741) * tt - 0.284496736) * tt + 0.254829592) * tt * Math.exp(-z * z))
            return Qt.rgba(tint.r, tint.g, tint.b, strength * 0.5 * (1 - erf))
        }
        x: cx - ext + 46 * k
        y: cy - ext - 34 * k
        width: ext * 2
        height: ext * 2
        transform: Scale { origin.x: blob.ext; origin.y: blob.ext; xScale: 1 + 0.1 * blob.k; yScale: (1 + 0.1 * blob.k) * blob.ry / blob.rx }
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: blob.ext; centerY: blob.ext; centerRadius: blob.ext
                focalX: blob.ext; focalY: blob.ext
                GradientStop { position: 0.0; color: blob.a(0) }
                GradientStop { position: 0.125; color: blob.a(1) }
                GradientStop { position: 0.25; color: blob.a(2) }
                GradientStop { position: 0.375; color: blob.a(3) }
                GradientStop { position: 0.5; color: blob.a(4) }
                GradientStop { position: 0.625; color: blob.a(5) }
                GradientStop { position: 0.75; color: blob.a(6) }
                GradientStop { position: 0.875; color: blob.a(7) }
                GradientStop { position: 1.0; color: blob.a(8) }
            }
            startX: 0; startY: 0
            PathLine { x: blob.width; y: 0 }
            PathLine { x: blob.width; y: blob.height }
            PathLine { x: 0; y: blob.height }
            PathLine { x: 0; y: 0 }
        }
    }
}
