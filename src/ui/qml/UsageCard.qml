import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// Settings > Usage (canvas SettingsUsage + kit.js Storage Meter): the total, a bar of shares,
// one row per kind that opens with details, and stacked bars for the last 14 days.
ColumnLayout {
    id: uc
    spacing: 18
    property var info: Store.breakdown(14)
    Connections { target: Store; function onSpentChanged() { uc.info = Store.breakdown(14) } }
    onVisibleChanged: if (visible) { info = Store.breakdown(14); meter.sel = -1; meter.replay() }

    readonly property var colors: ({ voice: "#6366f1", paraphrase: "#f59e0b", translate: "#ec4899", fix: "#14b8a6" })
    readonly property var names: ({ voice: qsTr("Voice to text"), paraphrase: qsTr("Paraphrase", "history kind"),
                                    translate: qsTr("Translation", "history kind"), fix: qsTr("Fix", "history kind") })
    readonly property real total: info.total || 0
    property string open: ""

    function money(v) { return "$" + (v < 0.01 && v > 0 ? v.toFixed(4) : v.toFixed(2)) }
    function pct(v) { return total > 0 ? Math.round(v / total * 100) : 0 }
    function detail(p) {
        if (p.kind === "voice") {
            const m = Math.round(p.units)
            return m >= 60 ? qsTr("%1 h %2 min of voice").arg(Math.floor(m / 60)).arg(m % 60) : qsTr("%1 min of voice").arg(m)
        }
        return qsTr("%n request(s)", "", p.count) + ", " + qsTr("%1 thousand tokens").arg((p.units / 1000).toFixed(1))
    }

    RowLayout {
        Layout.fillWidth: true
        Text { Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; text: qsTr("Spent in total"); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
        Text {
            horizontalAlignment: Text.AlignRight
            text: (uc.info.since ? qsTr("Since %1").arg(new Date(uc.info.since).toLocaleDateString(Qt.locale(), "d MMMM")) + "\n" : "") + qsTr("An approximate sum")
            color: Theme.muted; font.pixelSize: 13; lineHeight: 1.2
        }
    }
    // canvas data-ms-storage: the total rolls digit by digit, the bar parts grow one after another,
    // a row opens its details under a moving highlight while the other parts dim
    ColumnLayout {
        id: meter
        Layout.fillWidth: true
        Layout.topMargin: -6
        spacing: 0
        property int sel: -1
        // the meter plays again each time the section is opened (the canvas mounts it then)
        signal replay()
        readonly property var parts: uc.total > 0 ? (uc.info.parts || []).filter(p => p.cost > 0) : []

        // ---- the total, an odometer
        Row {
            height: 40
            // canvas: "$" then a 4 px gap and 2 px margin before the digits
            Text { text: "$"; color: Theme.text; font.pixelSize: 34; font.weight: Font.DemiBold; font.letterSpacing: -1; height: 40; verticalAlignment: Text.AlignVCenter; rightPadding: 6 }
            Repeater {
                id: digits
                // the same precision as the rows: four digits below a cent, so $0.0008 is not "$0.00" (B-012)
                model: (uc.total > 0 && uc.total < 0.01 ? uc.total.toFixed(4) : uc.total.toFixed(2)).split("")
                Item {
                    id: dg
                    required property string modelData
                    required property int index
                    readonly property bool sep: modelData === "."
                    readonly property int n: digits.count
                    width: sep ? 34 * 0.28 : 34 * 0.62
                    height: 40
                    clip: true
                    // columns settle right to left: 0.3 s + 0.05 s per place from the right
                    Spring { id: yS; stiffness: 260; damping: 22 + dg.index * 2; to: 0 }
                    Timer { id: dgT; running: !dg.sep; interval: 300 + (dg.n - 1 - dg.index) * 50; onTriggered: yS.to = Number(dg.modelData) }
                    Connections { target: meter; function onReplay() { if (!dg.sep) { yS.to = 0; yS.jump(0); dgT.restart() } } }
                    Text { visible: dg.sep; anchors.centerIn: parent; text: "."; color: Theme.text; font.pixelSize: 34; font.weight: Font.DemiBold }
                    Column {
                        visible: !dg.sep
                        y: -yS.value * 40
                        Repeater {
                            model: 10
                            Text {
                                required property int index
                                width: dg.width; height: 40
                                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                text: index
                                color: Theme.text; font.pixelSize: 34; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
                            }
                        }
                    }
                    // the soft top and bottom edges of the window (mask 16 % … 84 %)
                    Rectangle { visible: !dg.sep; width: parent.width; height: 7; gradient: Gradient { GradientStop { position: 0; color: Theme.surface } GradientStop { position: 1; color: Qt.alpha(Theme.surface, 0) } } }
                    Rectangle { visible: !dg.sep; y: 33; width: parent.width; height: 7; gradient: Gradient { GradientStop { position: 0; color: Qt.alpha(Theme.surface, 0) } GradientStop { position: 1; color: Theme.surface } } }
                }
            }
        }

        // ---- the bar of shares, 14 px
        Item {
            Layout.fillWidth: true
            Layout.topMargin: 14
            Layout.bottomMargin: 12
            implicitHeight: 14
            Rectangle { anchors.fill: parent; radius: 7; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.07); visible: uc.total <= 0 }
            Item {
                id: bar
                anchors.fill: parent
                readonly property var parts: meter.parts
                // shares of the width: a tiny part still gets a 14 px dot, so they always fit
                readonly property var widths: {
                    const n = parts.length
                    if (!n) return []
                    const gap = 3
                    let avail = width - gap * (n - 1), small = new Set(), changed = true
                    while (changed) {
                        changed = false
                        const rest = parts.reduce((a, p, i) => small.has(i) ? a : a + p.cost, 0)
                        const room = avail - small.size * 14
                        parts.forEach((p, i) => { if (!small.has(i) && room * p.cost / rest < 14) { small.add(i); changed = true } })
                    }
                    const rest = parts.reduce((a, p, i) => small.has(i) ? a : a + p.cost, 0)
                    const room = Math.max(0, avail - small.size * 14)
                    return parts.map((p, i) => small.has(i) ? 14 : room * p.cost / rest)
                }
                Repeater {
                    id: segs
                    model: bar.parts
                    Rectangle {
                        id: seg
                        required property var modelData
                        required property int index
                        // grows from nothing, 0.15 s + 0.06 s apart (260/24)
                        Spring { id: wS; stiffness: 260; damping: 24; to: 0 }
                        Timer { id: segT; running: true; interval: 150 + seg.index * 60; onTriggered: wS.to = 1 }
                        Connections { target: meter; function onReplay() { wS.to = 0; wS.jump(0); segT.restart() } }
                        Spring { id: popS; stiffness: 520; damping: 16; to: 1; value: 1 }
                        Spring { id: dimS; stiffness: 420; damping: 32; to: meter.sel < 0 || meter.sel === seg.index ? 1 : 0.32 }
                        readonly property real full: bar.widths[index] || 0
                        readonly property real before: { let x = 0; for (let i = 0; i < index; ++i) x += (bar.widths[i] || 0) * Math.max(0, segs.itemAt(i) ? segs.itemAt(i).grow : 1) + 3; return x }
                        readonly property real grow: wS.value
                        x: before
                        width: Math.max(0, full * grow)
                        height: 14; radius: 7
                        color: uc.colors[modelData.kind]
                        opacity: Math.max(0, Math.min(1, dimS.value))
                        transform: Scale { origin.y: 7; yScale: Math.max(0.5, Math.min(1.1, 0.86 + 0.14 * popS.value)) }
                        function pop() { popS.jump(Math.min(popS.value, 0.5)); popS.to = 1 }
                    }
                }
            }
        }

        // ---- one row per kind; the highlight band moves to the open one (300/26, 260/24)
        Item {
            Layout.fillWidth: true
            implicitHeight: rowsCol.implicitHeight
            Spring { id: hlY; stiffness: 300; damping: 26; to: Math.max(0, meter.sel) * 44 }
            Spring { id: hlO; stiffness: 420; damping: 32; to: meter.sel >= 0 ? 1 : 0 }
            Rectangle {
                width: parent.width
                y: hlY.value
                height: 94
                radius: 18
                color: Theme.dark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.04)
                opacity: Math.max(0, Math.min(1, hlO.value))
            }
            Column {
                id: rowsCol
                width: parent.width
                Repeater {
                    model: meter.parts
                    Column {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool on: meter.sel === index
                        width: rowsCol.width
                        Spring { id: openS; stiffness: 260; damping: 24; to: row.on ? 1 : 0 }
                        Spring { id: dotS; stiffness: 520; damping: 16; to: 1; value: 1 }
                        AbstractButton {
                            id: rb
                            width: parent.width
                            height: 44
                            hoverEnabled: true
                            onClicked: {
                                bump.restart()
                                meter.sel = meter.sel === row.index ? -1 : row.index
                                if (meter.sel === row.index) { dotS.jump(0.4); dotS.to = 1; if (segs.itemAt(row.index)) segs.itemAt(row.index).pop() }
                            }
                            Accessible.name: uc.names[row.modelData.kind]
                            // press: 1 → 0.97 → 1 with a bounce (0.26 s)
                            SequentialAnimation {
                                id: bump
                                NumberAnimation { target: rb; property: "scale"; to: 0.97; duration: 90 }
                                NumberAnimation { target: rb; property: "scale"; to: 1; duration: 170; easing.type: Easing.OutBack; easing.overshoot: 3 }
                            }
                            background: null
                            contentItem: RowLayout {
                                spacing: 10
                                Rectangle { Layout.leftMargin: 12; width: 10; height: 10; radius: 5; color: uc.colors[row.modelData.kind]; scale: Math.max(0, dotS.value) }
                                Text {
                                    Layout.fillWidth: true
                                    text: uc.names[row.modelData.kind]
                                    color: rb.hovered || row.on ? Theme.text : Theme.text2
                                    Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 200 } }
                                    font.pixelSize: 14; font.weight: Font.Medium
                                }
                                Text { Layout.rightMargin: 12; text: uc.money(row.modelData.cost) + " (" + uc.pct(row.modelData.cost) + "%)"; color: Theme.muted; font.pixelSize: 14; font.features: { "tnum": 1 } }
                            }
                        }
                        // the details, 50 px when open
                        Item {
                            width: parent.width
                            height: 50 * Math.max(0, Math.min(1.06, openS.value))
                            clip: true
                            Text {
                                x: 32
                                y: (50 - 6 - height) / 2 + (1 - Math.max(0, Math.min(1, openS.value))) * -8
                                text: uc.detail(row.modelData)
                                color: Theme.muted; font.pixelSize: 13
                                opacity: Math.max(0, Math.min(1, openS.value * 1.8 - 0.8))
                            }
                        }
                    }
                }
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10
        Text { text: qsTr("By day"); color: Theme.muted; font.pixelSize: 13; font.weight: Font.DemiBold }
        Item {
            Layout.fillWidth: true
            implicitHeight: 90
            readonly property real peak: Math.max(0.0001, ...(uc.info.days || []).map(d => (d.voice || 0) + (d.paraphrase || 0) + (d.translate || 0) + (d.fix || 0)))
            Row {
                id: cols
                anchors.fill: parent
                spacing: 6
                Repeater {
                    model: uc.info.days || []
                    Item {
                        id: col
                        required property var modelData
                        required property int index
                        width: (cols.width - 6 * 13) / 14
                        height: cols.height
                        readonly property real scale: 86 / cols.parent.peak
                        ToolTip.visible: tipArea.containsMouse
                        ToolTip.text: new Date(modelData.date).toLocaleDateString(Qt.locale(), "d MMMM") + ": " +
                                      uc.money((modelData.voice || 0) + (modelData.paraphrase || 0) + (modelData.translate || 0) + (modelData.fix || 0))
                        // Settings:32, :354: .col{animation: rise .7s cubic-bezier(.2,.8,.2,1)}, scaleY 0 → 1 from the
                        // bottom, i * 35 ms apart, each time the card shows (D-067)
                        property real grow: 1
                        SequentialAnimation {
                            id: riseA
                            PropertyAction { target: col; property: "grow"; value: 0 }
                            PauseAnimation { duration: col.index * 35 }
                            NumberAnimation { target: col; property: "grow"; to: 1; duration: 700; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0.8, 0.2, 1, 1, 1] }
                        }
                        onVisibleChanged: if (visible && Motion.level > 0) riseA.restart()
                        Component.onCompleted: if (visible && Motion.level > 0) riseA.restart()
                        Column {
                            id: stack
                            anchors.bottom: parent.bottom
                            width: col.width
                            spacing: 1
                            transform: Scale { origin.y: stack.height; yScale: col.grow }
                            readonly property var keys: ["fix", "translate", "paraphrase", "voice"]
                            Repeater {
                                model: stack.keys
                                Rectangle {
                                    required property string modelData
                                    required property int index
                                    readonly property real v: col.modelData[modelData] || 0
                                    // only the top segment is rounded (2px 2px 0 0)
                                    readonly property bool isTop: stack.keys.slice(0, index).every(k => !(col.modelData[k] > 0))
                                    width: stack.width
                                    height: v > 0 ? Math.max(2, v * col.scale) : 0
                                    visible: height > 0
                                    color: uc.colors[modelData]
                                    topLeftRadius: isTop ? 2 : 0
                                    topRightRadius: isTop ? 2 : 0
                                }
                            }
                        }
                        MouseArea { id: tipArea; anchors.fill: parent; hoverEnabled: true }
                    }
                }
            }
        }
    }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: qsTr("The program counts by itself from OpenAI answers and model prices, so the sum is approximate; the exact one is in your OpenAI account. There are no limits, this is only statistics.")
        color: Theme.muted; font.pixelSize: 12; lineHeight: 1.2
    }
}
