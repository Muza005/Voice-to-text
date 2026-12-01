import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// Small pill with the text and dictation language (canvas "Язык текста и диктовки").
AbstractButton {
    id: pill
    readonly property var names: ({ auto: qsTr("Auto"), ru: "Русский", en: "English", tr: "Türkçe", uz: "Oʻzbekcha" })
    // Canvas: 28 px pill, 8 px inside on both sides, 6 px between icon, name and chevron.
    implicitHeight: 28
    leftPadding: 8
    rightPadding: 8
    implicitWidth: row.implicitWidth + leftPadding + rightPadding
    hoverEnabled: true
    Accessible.name: qsTr("Text language: %1").arg(names[Settings.speechLanguage])
    ToolTip.visible: hovered && !menu.visible; ToolTip.delay: 600; ToolTip.text: qsTr("Language of the text and of dictation")
    onClicked: menu.visible ? menu.close() : menu.open()
    background: Rectangle { radius: 14; color: Theme.bg; border.color: menu.visible ? Theme.accentText : Theme.border }
    contentItem: RowLayout {
        id: row
        spacing: 6
        Icon { name: "languages"; size: 14; color: Theme.text }
        Text { text: pill.names[Settings.speechLanguage]; color: Theme.text; font.pixelSize: 12; font.weight: Font.DemiBold }
        Icon { name: "chevron-down"; size: 13; color: Theme.muted; rotation: menu.visible ? 180 : 0; Behavior on rotation { NumberAnimation { duration: 200 } } }
    }
    Popup {
        id: menu
        y: pill.height + 8
        width: 240
        padding: 6
        // the whole card takes the press, gaps between rows included: nothing goes to the field under it (B-003)
        background: Rectangle { radius: 14; color: Theme.surface; border.color: Theme.border2; MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons } }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.level === 0 ? 0 : 140 } }
        contentItem: Column {
            spacing: 0
            Repeater {
                model: ["auto", "ru", "en", "tr", "uz"]
                AbstractButton {
                    id: opt
                    required property string modelData
                    width: 228; height: 38
                    // only while the menu is up: a hover left over from the last time it was open would
                    // keep a row tinted (B-002)
                    hoverEnabled: menu.opened
                    onClicked: { Settings.speechLanguage = modelData; menu.close() }
                    background: Rectangle { radius: 9; color: opt.hovered && menu.opened ? Theme.tint : "transparent" }
                    contentItem: RowLayout {
                        Text { Layout.leftMargin: 8; Layout.fillWidth: true; text: pill.names[opt.modelData]; color: Theme.text; font.pixelSize: 14 }
                        Icon { Layout.rightMargin: 8; name: "check"; size: 16; color: Theme.accentText; visible: Settings.speechLanguage === opt.modelData }
                    }
                }
            }
            Text {
                width: 228
                topPadding: 6; leftPadding: 8; rightPadding: 8; bottomPadding: 4
                wrapMode: Text.Wrap
                text: qsTr("Detected from the text by itself. This choice also sets the dictation language.")
                color: Theme.muted; font.pixelSize: 12
            }
        }
    }
}
