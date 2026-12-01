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
    onVisibleChanged: if (visible) info = Store.breakdown(14)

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
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: -6
        spacing: 0
        Text {
            text: "$ " + uc.total.toFixed(2)
            color: Theme.text; font.pixelSize: 34; font.weight: Font.DemiBold; font.letterSpacing: -1
            font.features: { "tnum": 1 }
        }
        // bar of shares, 14 px with gaps between parts
        Item {
            Layout.fillWidth: true
            Layout.topMargin: 14
            Layout.bottomMargin: 12
            implicitHeight: 14
            Rectangle { anchors.fill: parent; radius: 7; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.07); visible: uc.total <= 0 }
            Row {
                id: bar
                anchors.fill: parent
                spacing: 3
                readonly property var parts: uc.total > 0 ? (uc.info.parts || []).filter(p => p.cost > 0) : []
                // Shares of the width: a tiny part still gets a 14 px dot, the others share what is
                // left in proportion, so together they always fit the card.
                readonly property var widths: {
                    const n = parts.length
                    if (!n) return []
                    let avail = width - spacing * (n - 1), small = new Set(), changed = true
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
                    model: bar.parts
                    Rectangle {
                        required property var modelData
                        required property int index
                        width: bar.widths[index] || 0
                        height: 14; radius: 7
                        color: uc.colors[modelData.kind]
                    }
                }
            }
        }
        Repeater {
            model: uc.info.parts || []
            ColumnLayout {
                id: row
                required property var modelData
                Layout.fillWidth: true
                spacing: 0
                AbstractButton {
                    id: rb
                    Layout.fillWidth: true
                    implicitHeight: 44
                    hoverEnabled: true
                    onClicked: uc.open = uc.open === row.modelData.kind ? "" : row.modelData.kind
                    Accessible.name: uc.names[row.modelData.kind]
                    background: Rectangle { radius: 12; color: rb.hovered || uc.open === row.modelData.kind ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0, 0, 0, 0.04)) : "transparent" }
                    contentItem: RowLayout {
                        spacing: 10
                        Rectangle { Layout.leftMargin: 12; width: 10; height: 10; radius: 5; color: uc.colors[row.modelData.kind] }
                        Text { Layout.fillWidth: true; text: uc.names[row.modelData.kind]; color: rb.hovered || uc.open === row.modelData.kind ? Theme.text : Theme.text2; font.pixelSize: 14; font.weight: Font.Medium }
                        Text { Layout.rightMargin: 12; text: uc.money(row.modelData.cost) + " (" + uc.pct(row.modelData.cost) + "%)"; color: Theme.muted; font.pixelSize: 14; font.features: { "tnum": 1 } }
                    }
                }
                Item {
                    Layout.fillWidth: true
                    implicitHeight: uc.open === row.modelData.kind ? 44 : 0
                    clip: true
                    Behavior on implicitHeight { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                    Text { x: 32; y: 6; text: uc.detail(row.modelData); color: Theme.muted; font.pixelSize: 13 }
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
                        Column {
                            id: stack
                            anchors.bottom: parent.bottom
                            width: col.width
                            spacing: 1
                            Repeater {
                                model: ["fix", "translate", "paraphrase", "voice"]
                                Rectangle {
                                    required property string modelData
                                    readonly property real v: col.modelData[modelData] || 0
                                    width: stack.width
                                    height: v > 0 ? Math.max(2, v * col.scale) : 0
                                    visible: height > 0
                                    color: uc.colors[modelData]
                                    radius: 2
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
