import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// Small pill with the text and dictation language (canvas "Язык текста и диктовки", Main:181-196,
// D-013): a spring dropdown (data-ms-dd). The pill always names a language: the chosen one, or
// the one found in the text; the name rolls in (340/26), the chevron turns on 300/18.
AbstractButton {
    id: pill
    property string sourceText: ""
    // the panel variant (EdgePanels:176-187): 22 px, tinted, no icon, a smaller menu
    property bool compact: false
    readonly property var names: ({ ru: "Русский", en: "English", tr: "Türkçe", uz: "Oʻzbekcha" })
    readonly property string shown: {
        if (names[Settings.speechLanguage]) return Settings.speechLanguage
        const d = sourceText.trim() ? TextJob.detectLanguage(sourceText) : ""
        return names[d] ? d : (Settings.language === "en" ? "en" : "ru")
    }
    readonly property bool open: menu.isOpen
    readonly property color tone: compact ? Theme.accentText : Theme.text
    // Canvas: 28 px pill, 8 px inside on both sides, 6 px between icon, name and chevron.
    implicitHeight: compact ? 22 : 28
    leftPadding: compact ? 7 : 8
    rightPadding: compact ? 6 : 8
    implicitWidth: row.implicitWidth + leftPadding + rightPadding
    hoverEnabled: true
    Accessible.name: qsTr("Text language: %1").arg(names[shown])
    ToolTip.visible: hovered && !open; ToolTip.delay: 600; ToolTip.text: qsTr("Language of the text and of dictation")

    Spring { id: ts; stiffness: 500; damping: 18; to: 1; value: 1 }
    Spring { id: chev; stiffness: 300; damping: 18; to: pill.open ? 1 : 0 }
    Spring { id: roll; stiffness: 340; damping: 26; to: 1; value: 1 }
    Spring { id: rollW; stiffness: 300; damping: 24; to: (pill.front ? slotB : slotA).implicitWidth }
    scale: ts.value
    onPressed: ts.jump(0.965)
    onClicked: menu.toggle()

    property int front: 0
    property bool first: true
    onShownChanged: applyValue()
    function applyValue() {
        const t = names[shown]
        if (first) { slotA.text = t; rollW.jump(slotA.implicitWidth); first = false; return }
        front = front ^ 1
        ;(front ? slotB : slotA).text = t
        roll.jump(0); roll.to = 1
        ts.jump(0.955)
    }
    Component.onCompleted: if (first) applyValue()

    background: Rectangle {
        radius: height / 2
        color: pill.compact ? Theme.tint : Theme.bg
        border.color: pill.open ? Theme.accentText : pill.compact ? "transparent" : Theme.border
    }
    contentItem: RowLayout {
        id: row
        spacing: pill.compact ? 4 : 6
        Icon { visible: !pill.compact; name: "languages"; size: 14; color: Theme.text }
        Item {
            implicitWidth: rollW.value
            implicitHeight: 20
            clip: true
            Text {
                id: slotA
                readonly property real r: pill.front === 0 ? roll.value : 1 - roll.value
                opacity: Math.max(0, Math.min(1, r))
                y: pill.front === 0 ? (1 - roll.value) * 20 : -roll.value * 20
                height: 20; verticalAlignment: Text.AlignVCenter
                color: pill.tone; font.pixelSize: pill.compact ? 11.5 : 12; font.weight: Font.DemiBold
            }
            Text {
                id: slotB
                readonly property real r: pill.front === 1 ? roll.value : 1 - roll.value
                opacity: Math.max(0, Math.min(1, r))
                y: pill.front === 1 ? (1 - roll.value) * 20 : -roll.value * 20
                height: 20; verticalAlignment: Text.AlignVCenter
                color: pill.tone; font.pixelSize: pill.compact ? 11.5 : 12; font.weight: Font.DemiBold
            }
        }
        Icon { name: "chevron-down"; size: pill.compact ? 11 : 13; color: pill.tone; rotation: 180 * chev.value }
    }
    SpringMenu {
        id: menu
        // canvas: left 0, top 36 px, 220 wide, menuBg, border c.border, shadow .35
        gap: pill.compact ? 6 : 8
        menuWidth: pill.compact ? 196 : 220
        ticks: true
        current: pill.shown
        menuColor: Theme.menu
        borderColor: Theme.border
        shadowAlpha: 0.35
        model: ["ru", "en", "tr", "uz"].map(id => ({ label: pill.names[id], value: id }))
        pad: pill.compact ? 5 : 6; rowHeight: pill.compact ? 32 : 38; fontSize: pill.compact ? 13 : 14
        radius: pill.compact ? 12 : 14; rowRadius: pill.compact ? 8 : 10; rowSide: pill.compact ? 9 : 10; tickSize: pill.compact ? 14 : 16
        note: pill.compact ? "" : qsTr("Detected from the text by itself. This choice also sets the dictation language.")
        onPicked: (v) => Settings.speechLanguage = v
    }
}
