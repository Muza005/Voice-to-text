import QtQuick
import QtQuick.Controls.Basic
import VoiceToText.Core

// Date Range of the canvas (motion kit data-ms-cal), the period next to the history search:
// - three months up to today; days after today cannot be picked (history looks back);
// - the first click sets the start, moving the mouse previews the period (a band at half
//   strength), the second click (or letting go after a drag) sets the end; clicking the start
//   again clears it;
// - months slide on 420/41 springs and fade in from 0.4, the view height follows (260/24);
// - the band (caps of 18 px, 8 px where a row breaks) and the round day marks fade in 0.19 s
//   (the marks open as a growing circle); the title, the summary and the "N days" chip roll;
// - the popover opens on the dropdown springs: 400/34 fade, 300/23 scale from 0.9 × 0.6.
Popup {
    id: pop
    signal picked(date from, date to)
    property bool hasFrom: false      // kept for the caller: false clears the choice

    width: 320
    padding: 0
    // Closing runs the springs first: Escape and a press outside only start it.
    closePolicy: Popup.NoAutoClose
    enter: null
    exit: null
    property bool shown: false
    // the period now in force (invalid dates: none); the popover opens on it, or on today's month
    // with nothing chosen when there is none (B-005)
    property date fromDate: new Date(NaN)
    property date untilDate: new Date(NaN)
    onAboutToShow: { now = new Date(); syncToFilter(); shown = true }
    function syncToFilter() {
        const ok = fromDate.getTime && !isNaN(fromDate.getTime()) && untilDate.getTime && !isNaN(untilDate.getTime())
        if (!ok) { clear(); mi = months.length - 1; return }
        a = utcDay(fromDate.getFullYear(), fromDate.getMonth(), fromDate.getDate())
        b = utcDay(untilDate.getFullYear(), untilDate.getMonth(), untilDate.getDate())
        hover = -1; drag = false; mode = "done"
        const m = monthOf(b)
        mi = m >= 0 ? m : months.length - 1
    }
    function hideSoftly() { shown = false }
    // Development screenshots only: start on the 2nd day of the month, preview to the 14th, pick it.
    function devPreview() { goM(1); const f = months[1].first; down(f + 8); drag = false; move(f + 20) }
    function devRange() { devPreview(); commit(months[1].first + 20) }
    function toggleOpen() { if (shown) hideSoftly(); else if (visible) shown = true; else open() }
    onClosed: shown = false
    Shortcut { sequence: "Escape"; enabled: pop.shown; onActivated: pop.hideSoftly() }
    TapHandler {
        // a press anywhere in the window outside the popover
        parent: pop.parent && pop.parent.Window.window ? pop.parent.Window.window.contentItem : null
        enabled: pop.shown
        gesturePolicy: TapHandler.DragThreshold
        grabPermissions: PointerHandler.TakeOverForbidden
        onPressedChanged: if (pressed) {
            const w = pop.parent.Window.window.contentItem
            const p = pop.contentItem.mapFromItem(w, point.position.x, point.position.y)
            const q = pop.parent.mapFromItem(w, point.position.x, point.position.y)
            const onButton = q.x >= 0 && q.y >= 0 && q.x <= pop.parent.width && q.y <= pop.parent.height
            if (!onButton && (p.x < 0 || p.y < 0 || p.x > pop.width || p.y > pop.height)) pop.hideSoftly()
        }
    }
    onHasFromChanged: if (!hasFrom) clear(true)
    Connections { target: oS; function onValueChanged() { if (!pop.shown && oS.value < 0.01 && pop.visible) pop.close() } }
    // closing by Escape or a click outside: run the springs first
    Spring { id: oS; stiffness: 400; damping: 34; to: pop.shown ? 1 : 0 }
    Spring { id: pS; stiffness: 300; damping: 23; to: pop.shown ? 1 : 0 }
    opacity: Math.max(0, Math.min(1, oS.value))

    // ---------------------------------------------------------------- dates
    readonly property int ch: 40
    property date now: new Date()      // refreshed on every opening (the app may run for days)
    function utcDay(y, m, d) { return Math.round(Date.UTC(y, m, d) / 86400000) }
    readonly property var months: {
        const out = []
        for (const k of [-2, -1, 0]) {
            const d = new Date(now.getFullYear(), now.getMonth() + k, 1)
            const y = d.getFullYear(), m = d.getMonth()
            const len = new Date(y, m + 1, 0).getDate()
            const name = Qt.locale().standaloneMonthName(m, Locale.LongFormat)
            out.push({ y: y, m: m, len: len, offset: (new Date(y, m, 1).getDay() + 6) % 7,
                       first: utcDay(y, m, 1), name: name.charAt(0).toUpperCase() + name.slice(1),
                       short: Qt.locale().monthName(m, Locale.ShortFormat).replace(".", "") })
        }
        return out
    }
    readonly property int today: utcDay(now.getFullYear(), now.getMonth(), now.getDate())
    function monthOf(d) { return months.findIndex(M => d >= M.first && d < M.first + M.len) }
    function label(d) { const M = months[monthOf(d)]; return (d - M.first + 1) + " " + M.short }
    function rangeText() { return monthOf(a) === monthOf(b) ? (a - months[monthOf(a)].first + 1) + "–" + label(b) : label(a) + " – " + label(b) }
    function toDate(d) { const t = new Date(d * 86400000); return new Date(t.getUTCFullYear(), t.getUTCMonth(), t.getUTCDate()) }

    property int a: -1
    property int b: -1
    property int hover: -1
    property string mode: "idle"     // idle, end, done
    property bool drag: false
    property int mi: 2
    property int dir: 1

    function clear(silent) { a = -1; b = -1; hover = -1; mode = "idle"; drag = false }
    function commit(d) { b = d; hover = -1; mode = "done"; drag = false; picked(toDate(a), toDate(b)) }
    function down(d) {
        if (d < 0) return
        if (mode !== "idle" && d === a) { clear(); return }
        if (mode === "end" && d > a) { commit(d); return }
        a = d; b = -1; hover = -1; mode = "end"; drag = true
    }
    function move(d) { if (mode === "end" && d !== hover) hover = d }
    function up() { if (!drag) return; drag = false; if (mode === "end" && hover > a) commit(hover) }
    function goM(i) {
        if (i < 0 || i >= months.length || i === mi) return
        dir = i > mi ? 1 : -1
        mi = i
    }
    // the band and its strength: preview 0.5 while choosing, 1 once chosen (0.19 s fades)
    readonly property int bandA: a
    readonly property int bandB: mode === "done" ? b : hover > a ? hover : -1
    readonly property real bandTarget: mode === "done" ? 1 : (mode === "end" && hover > a) ? 0.5 : 0
    property real bandAlpha: bandTarget
    Behavior on bandAlpha { enabled: pop.mode === "done" || pop.bandTarget === 0; NumberAnimation { duration: Motion.level === 0 ? 0 : 190; easing.type: pop.bandTarget > pop.bandAlpha ? Easing.OutCubic : Easing.InCubic } }

    // ---------------------------------------------------------------- look
    background: Item {
        Rectangle {
            id: face
            anchors.fill: parent
            radius: 24
            color: Theme.dark ? "#1c2027" : Theme.surface
            border.color: Theme.border
            transformOrigin: Item.Top
            transform: [
                Scale { origin.x: face.width * 0.85; origin.y: 0
                        xScale: 0.9 + 0.1 * Math.min(1.06, Math.max(0, pS.value)); yScale: 0.6 + 0.4 * Math.min(1.06, Math.max(0, pS.value)) },
                Translate { y: (1 - pS.value) * -8 }
            ]
        }
    }
    contentItem: Item {
        implicitHeight: col.implicitHeight + 30
        transform: [
            Scale { origin.x: 320 * 0.85; origin.y: 0
                    xScale: 0.9 + 0.1 * Math.min(1.06, Math.max(0, pS.value)); yScale: 0.6 + 0.4 * Math.min(1.06, Math.max(0, pS.value)) },
            Translate { y: (1 - pS.value) * -8 }
        ]
        Column {
            id: col
            x: 14; y: 16
            width: 320 - 28
            // head: the rolling month title and the arrows
            Item {
                width: parent.width; height: 32
                Roll {
                    x: 6; anchors.verticalCenter: parent.verticalCenter
                    text: pop.months[pop.mi].name + " " + pop.months[pop.mi].y
                    dir: pop.dir
                    color: Theme.text; pixelSize: 14; weight: Font.DemiBold
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Repeater {
                        model: [-1, 1]
                        AbstractButton {
                            id: arrow
                            required property int modelData
                            width: 32; height: 32
                            hoverEnabled: true
                            enabled: modelData < 0 ? pop.mi > 0 : pop.mi < pop.months.length - 1
                            opacity: enabled ? 1 : 0.3
                            onClicked: pop.goM(pop.mi + modelData)
                            Accessible.name: modelData < 0 ? qsTr("Previous month") : qsTr("Next month")
                            background: Rectangle { radius: 16; color: arrow.hovered && arrow.enabled ? Qt.alpha(Theme.text, 0.09) : Qt.alpha(Theme.text, 0.05) }
                            contentItem: Item {
                                Canvas {
                                    anchors.centerIn: parent; width: 18; height: 18
                                    property color c: Theme.text
                                    onCChanged: requestPaint()
                                    onPaint: {
                                        const g = getContext("2d"); g.reset(); g.scale(18 / 24, 18 / 24)
                                        g.strokeStyle = c; g.lineWidth = 2; g.lineCap = "round"; g.lineJoin = "round"
                                        g.beginPath()
                                        if (arrow.modelData < 0) { g.moveTo(14.5, 6); g.lineTo(8.5, 12); g.lineTo(14.5, 18) }
                                        else { g.moveTo(9.5, 6); g.lineTo(15.5, 12); g.lineTo(9.5, 18) }
                                        g.stroke()
                                    }
                                }
                            }
                        }
                    }
                }
            }
            // week days
            Row {
                topPadding: 12
                Repeater {
                    model: [1, 2, 3, 4, 5, 6, 0]
                    Text {
                        required property int modelData
                        width: col.width / 7; height: 20
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        text: { const n = Qt.locale().dayName(modelData, Locale.ShortFormat); return n.charAt(0).toUpperCase() + n.slice(1) }
                        color: Theme.dark ? "#828282" : Theme.muted
                        font.pixelSize: 12; font.weight: Font.Medium
                    }
                }
            }
            // the months
            Item {
                id: view
                width: parent.width
                y: 4
                Spring { id: hS; stiffness: 260; damping: 24; to: Math.ceil((pop.months[pop.mi].offset + pop.months[pop.mi].len) / 7) * pop.ch }
                height: hS.value + 4
                clip: true
                Repeater {
                    model: pop.months.length
                    MonthView { required property int index; idx: index }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    function dayAt(mx, my) {
                        const M = pop.months[pop.mi], w = view.width / 7
                        const col = Math.floor(mx / w), row = Math.floor(my / pop.ch)
                        const k = row * 7 + col - M.offset
                        if (k < 0 || k >= M.len) return -1
                        const d = M.first + k
                        return d <= pop.today ? d : -1
                    }
                    onPressed: (m) => pop.down(dayAt(m.x, m.y))
                    onPositionChanged: (m) => { if (pop.drag || pop.mode === "end") pop.move(dayAt(m.x, m.y)) }
                    onExited: if (!pop.drag && pop.mode === "end") pop.move(-1)
                    onReleased: pop.up()
                }
            }
            // foot: the rolling summary and the days chip
            Item {
                width: parent.width; height: 32 + 10
                Roll {
                    x: 6; y: 10 + (32 - height) / 2
                    text: pop.a < 0 ? qsTr("Pick the start") : pop.b < 0 ? qsTr("%1, the end?").arg(pop.label(pop.a)) : pop.rangeText()
                    color: Theme.dark ? Qt.rgba(1, 1, 1, 0.78) : Theme.text2; pixelSize: 13; weight: Font.Medium
                }
                Rectangle {
                    id: chip
                    readonly property bool on: pop.b >= 0
                    anchors.right: parent.right; anchors.rightMargin: 4
                    y: 10 + 2
                    height: 28
                    width: chipRoll.implicitWidth + 24
                    radius: 14
                    color: Qt.alpha(Theme.accent, 0.18)
                    opacity: on ? 1 : 0
                    scale: 0.9 + 0.1 * opacity
                    Behavior on opacity { NumberAnimation { duration: 190; easing.type: chip.on ? Easing.OutCubic : Easing.InCubic } }
                    Roll {
                        id: chipRoll
                        anchors.centerIn: parent
                        text: pop.b >= 0 ? qsTr("%n day(s)", "", pop.b - pop.a + 1) : ""
                        color: Theme.accentText; pixelSize: 12; weight: Font.DemiBold
                    }
                }
            }
        }
    }

    // One month: the cells, the band rows behind them, the day marks over them. It slides in from
    // the side it comes from and fades from 0.4 (420/41).
    component MonthView: Item {
        id: mv
        property int idx
        readonly property var mo: pop.months[idx]
        readonly property real w: view.width / 7
        readonly property int rows: Math.ceil((mo.offset + mo.len) / 7)
        readonly property bool current: pop.mi === idx
        width: view.width
        height: rows * pop.ch
        Spring { id: xS; stiffness: 420; damping: 41; to: mv.current ? 0 : (mv.idx < pop.mi ? -view.width : view.width) }
        Spring { id: aS; stiffness: 420; damping: 41; to: mv.current ? 1 : 0 }
        onCurrentChanged: if (current) { aS.jump(0.4); aS.to = 1 }
        x: xS.value
        opacity: Math.max(0, Math.min(1, aS.value))
        visible: opacity > 0.01
        function track(d) { return (mo.offset + d - mo.first) * w + w / 2 }

        // the band, one piece per row
        Repeater {
            model: mv.rows
            Rectangle {
                required property int index
                readonly property real rowLen: 7 * mv.w
                readonly property real r0: index * rowLen
                readonly property real lo0: pop.bandA >= 0 && pop.bandB >= 0 ? mv.track(pop.bandA) - 18 : 0
                readonly property real hi0: pop.bandA >= 0 && pop.bandB >= 0 ? mv.track(pop.bandB) + 18 : 0
                readonly property real lo: Math.max(lo0, mv.mo.offset * mv.w)
                readonly property real hi: Math.min(hi0, (mv.mo.offset + mv.mo.len) * mv.w)
                readonly property real l: Math.max(lo, r0 + 2)
                readonly property real rr: Math.min(hi, r0 + rowLen - 2)
                readonly property bool show: pop.bandA >= 0 && pop.bandB >= 0 && rr - l >= 1 && pop.bandAlpha > 0.002
                visible: show
                x: l - r0
                y: index * pop.ch + 2
                width: Math.max(0, rr - l)
                height: 36
                // caps: 18 at the period's ends, 8 where a row breaks; the two halves are drawn
                // opaque in one layer so their overlap does not show
                color: "transparent"
                readonly property real capL: l === lo0 ? 18 : 8
                readonly property real capR: rr === hi0 ? 18 : 8
                layer.enabled: show
                opacity: pop.bandAlpha * (Theme.dark ? 0.07 : 0.06)
                Rectangle { width: Math.min(parent.width, parent.width / 2 + 18); height: 36; radius: parent.capL; color: parent.fill }
                Rectangle { x: parent.width - width; width: Math.min(parent.width, parent.width / 2 + 18); height: 36; radius: parent.capR; color: parent.fill }
                readonly property color fill: Theme.dark ? "white" : "black"
                transform: Scale { origin.y: 18; yScale: 0.9 + 0.1 * Math.min(1, pop.bandAlpha / 0.5) }
            }
        }
        // the days
        Repeater {
            model: mv.mo.len
            Text {
                required property int index
                readonly property int d: mv.mo.first + index
                readonly property int cell: mv.mo.offset + index
                readonly property bool future: d > pop.today
                readonly property bool inBand: pop.mode === "done" && d >= pop.a && d <= pop.b
                x: (cell % 7) * mv.w
                y: Math.floor(cell / 7) * pop.ch
                width: mv.w; height: pop.ch
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                text: index + 1
                font.pixelSize: 13; font.weight: Font.Medium; font.features: { "tnum": 1 }
                color: future ? (Theme.dark ? "#828282" : Theme.muted) : inBand ? Theme.text : (Theme.dark ? Qt.rgba(1, 1, 1, 0.78) : Theme.text2)
                opacity: future ? 0.45 : 1
                Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 190 } }
                Rectangle {
                    visible: parent.d === pop.today
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height - 8
                    width: 4; height: 4; radius: 2
                    color: Theme.muted
                }
            }
        }
        // the round marks of the start and the end, opening as a circle
        Repeater {
            model: [pop.a, pop.mode === "done" ? pop.b : -1]
            Item {
                id: mark
                required property int modelData
                readonly property bool here: modelData >= mv.mo.first && modelData < mv.mo.first + mv.mo.len
                property real p: here ? 1 : 0
                Behavior on p { NumberAnimation { duration: Motion.level === 0 ? 0 : 190; easing.type: mark.here ? Easing.OutCubic : Easing.InCubic } }
                readonly property int cell: mv.mo.offset + modelData - mv.mo.first
                x: (cell % 7) * mv.w + mv.w / 2 - 18
                y: Math.floor(cell / 7) * pop.ch + pop.ch / 2 - 18
                width: 36; height: 36
                visible: here && p > 0.002
                Rectangle {
                    anchors.centerIn: parent
                    width: 36 * mark.p; height: width; radius: width / 2
                    color: Theme.dark ? "#ffffff" : "#0e0f11"
                    clip: true
                    Text {
                        anchors.centerIn: parent
                        text: mark.modelData - mv.mo.first + 1
                        color: Theme.dark ? "#000000" : "#f4f3f1"
                        font.pixelSize: 13; font.weight: Font.Medium; font.features: { "tnum": 1 }
                    }
                    Rectangle {
                        visible: mark.modelData === pop.today
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height - 6
                        width: 4; height: 4; radius: 2
                        color: Theme.dark ? "#000000" : "#f4f3f1"
                    }
                }
            }
        }
    }

    // Text that rolls: the old one leaves up (or down), the new one comes from the other side,
    // blurring a little on the way (420/32).
    component Roll: Item {
        id: rl
        property string text
        property int dir: 1
        property color color
        property int pixelSize: 13
        property int weight: Font.Medium
        implicitWidth: Math.max(t1.implicitWidth, t2.implicitWidth)
        implicitHeight: t1.implicitHeight
        width: implicitWidth
        height: implicitHeight
        clip: true
        property bool front: false
        property bool started: false
        Spring { id: rS; stiffness: 420; damping: 32; to: 0 }
        onTextChanged: {
            if (!started) { t1.text = text; started = true; return }
            if (rS.value > 0.02 && (front ? t2 : t1).text) { (front ? t2 : t1).text = text; return }
            front = !front
            ;(front ? t2 : t1).text = text
            rS.jump(1); rS.to = 0
        }
        Component.onCompleted: { t1.text = text; started = true }
        Text { id: t1; color: rl.color; font.pixelSize: rl.pixelSize; font.weight: rl.weight
               readonly property real p: Math.max(0, Math.min(1, rS.value))
               y: rl.front ? -(1 - p) * height * rl.dir : p * height * rl.dir
               opacity: rl.front ? p : 1 - p }
        Text { id: t2; color: rl.color; font.pixelSize: rl.pixelSize; font.weight: rl.weight
               readonly property real p: Math.max(0, Math.min(1, rS.value))
               y: rl.front ? p * height * rl.dir : -(1 - p) * height * rl.dir
               opacity: rl.front ? 1 - p : p }
    }
}
