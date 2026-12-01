import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// One hotkey in Settings (canvas "Горячие клавиши"): switch, title and hint, the key field.
// Click the field and press a key or a mouse side button. Esc cancels. Two actions cannot share a key.
ColumnLayout {
    id: row
    property string title
    property string hint
    property bool on: true
    property string key
    property var others: []      // [{ key, title }] of the other enabled actions
    property bool divider: true
    signal toggled(bool on)
    signal keyPicked(string key)

    property bool capturing: false
    property string conflict: ""
    Layout.fillWidth: true
    spacing: 6

    function finish() {
        if (!capturing) return
        capturing = false
        Hotkeys.setPaused(false)
    }
    function offer(text) {
        if (!text) return
        for (const o of others) {
            if (Hotkeys.sameKey(o.key, text)) { conflict = o.title; return }
        }
        conflict = ""
        keyPicked(text)
        finish()
    }
    function pretty(k) { return k ? k.replace(/\+/g, " + ").replace("Mouse4", qsTr("Mouse back")).replace("Mouse5", qsTr("Mouse forward")).replace("MouseMiddle", qsTr("Mouse wheel")) : qsTr("Not set") }

    Item { Layout.preferredHeight: 4 }
    RowLayout {
        Layout.fillWidth: true
        spacing: 14
        ToggleSwitch { checked: row.on; onToggled: row.toggled(checked) }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text { text: row.title; color: Theme.text; font.pixelSize: 15; font.weight: Font.Medium; Layout.fillWidth: true; wrapMode: Text.Wrap }
            Text { text: row.hint; color: Theme.muted; font.pixelSize: 13; Layout.fillWidth: true; wrapMode: Text.Wrap }
        }
        AbstractButton {
            id: field
            implicitWidth: Math.max(140, label.implicitWidth + 28)
            implicitHeight: 40
            opacity: row.on ? 1 : 0.4
            focusPolicy: Qt.StrongFocus
            Accessible.name: row.title + ": " + label.text
            onClicked: {
                row.capturing = true
                row.conflict = ""
                Hotkeys.setPaused(true)
                forceActiveFocus()
            }
            onActiveFocusChanged: if (!activeFocus) row.finish()
            Keys.onPressed: (e) => {
                if (!row.capturing) return
                e.accepted = true
                if (e.key === Qt.Key_Escape) { row.conflict = ""; row.finish(); return }
                row.offer(Hotkeys.keyText(e.key, e.modifiers))
            }
            MouseArea {
                anchors.fill: parent
                enabled: row.capturing && Hotkeys.mouseButtons
                acceptedButtons: Qt.BackButton | Qt.ForwardButton | Qt.MiddleButton
                onPressed: (m) => row.offer(m.button === Qt.BackButton ? "Mouse4" : m.button === Qt.ForwardButton ? "Mouse5" : "MouseMiddle")
            }
            background: Rectangle {
                radius: 10
                color: Theme.surface3
                border.color: row.conflict ? Theme.danger : row.capturing ? Theme.accentText : Theme.border2
                Behavior on border.color { enabled: !Theme.changing; ColorAnimation { duration: 150 } }
            }
            contentItem: Text {
                id: label
                text: row.capturing ? qsTr("Press a key…") : row.pretty(row.key)
                color: row.capturing ? Theme.accentText : Theme.text
                font.pixelSize: 14
                font.weight: Font.DemiBold
                font.family: "monospace"
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
    Text {
        visible: row.conflict.length > 0
        Layout.fillWidth: true
        Layout.leftMargin: 60
        text: qsTr("This key is already set for «%1». Choose another one.").arg(row.conflict)
        color: Theme.danger
        font.pixelSize: 13
        wrapMode: Text.Wrap
    }
    Item { Layout.preferredHeight: 2 }
    Rectangle { visible: row.divider; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
}
