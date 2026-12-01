import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.Basic as C
import QtQuick.Layouts
import VoiceToText.Core

// Tags of one record (up to 5) and new tags (up to 20 in total, 20 characters, palette colours).
// Opened with recordId -1 it only creates a tag.
Popup {
    id: ed
    property var recordId: -1
    property var chosen: []
    property string newColor: "indigo"
    property string error: ""
    readonly property var colors: ["indigo", "purple", "blue", "teal", "green", "amber", "orange", "red", "pink", "graphite"]

    function openFor(id, current) {
        recordId = id
        chosen = (current || []).map(t => t.id)
        error = ""
        nameField.text = ""
        open()
        if (id < 0) nameField.forceActiveFocus()
    }

    // "Overlay" is also this app's indicator helper, so the Controls one is reached as C.Overlay.
    parent: C.Overlay.overlay
    anchors.centerIn: parent
    width: 420
    padding: 20
    modal: true
    dim: true
    background: Rectangle { radius: 20; color: Theme.surface; border.color: Theme.border2 }
    C.Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.level === 0 ? 0 : 180 }
            NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: Motion.level === 0 ? 0 : 260; easing.type: Easing.OutBack }
        }
    }

    contentItem: ColumnLayout {
        spacing: 14
        Text {
            text: ed.recordId >= 0 ? qsTr("Tags of the record") : qsTr("New tag")
            color: Theme.text; font.pixelSize: 18; font.weight: Font.DemiBold
        }
        Text {
            visible: ed.recordId >= 0
            Layout.fillWidth: true
            text: qsTr("Up to 5 tags on a record. Chosen: %1").arg(ed.chosen.length)
            color: Theme.muted; font.pixelSize: 13
        }
        Flow {
            visible: ed.recordId >= 0
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: History.tags
                TagFold {
                    required property var modelData
                    name: modelData.name
                    colorName: modelData.color
                    active: ed.chosen.indexOf(modelData.id) >= 0
                    dim: !active
                    onClicked: {
                        const c = ed.chosen.slice()
                        const i = c.indexOf(modelData.id)
                        if (i >= 0) c.splice(i, 1)
                        else if (c.length < 5) c.push(modelData.id)
                        else { ed.error = qsTr("A record can have up to 5 tags."); return }
                        ed.error = ""
                        ed.chosen = c
                    }
                }
            }
        }
        Rectangle { visible: ed.recordId >= 0; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: History.tags.length < 20
            TextField {
                id: nameField
                Layout.fillWidth: true
                maximumLength: 20
                placeholderText: qsTr("New tag, up to 20 characters")
                placeholderTextColor: Theme.muted
                color: Theme.text
                font.pixelSize: 14
                background: Rectangle { radius: 10; color: Theme.bg; border.color: nameField.activeFocus ? Theme.accentText : Theme.border; implicitHeight: 38 }
                onAccepted: addBtn.clicked()
            }
            PrimaryButton {
                id: addBtn
                text: qsTr("Add")
                onClicked: {
                    ed.error = History.createTag(nameField.text, ed.newColor)
                    if (ed.error) return
                    const t = History.tags
                    if (ed.recordId >= 0 && ed.chosen.length < 5) ed.chosen = ed.chosen.concat([t[t.length - 1].id])
                    nameField.text = ""
                    if (ed.recordId < 0) ed.close()
                }
            }
        }
        Row {
            visible: History.tags.length < 20
            spacing: 8
            Repeater {
                model: ed.colors
                AbstractButton {
                    required property string modelData
                    width: 24; height: 24
                    onClicked: ed.newColor = modelData
                    Accessible.name: modelData
                    background: Rectangle {
                        radius: 12
                        color: tagColor.tagPalette[parent.modelData]
                        border.width: ed.newColor === parent.modelData ? 2 : 0
                        border.color: Theme.text
                    }
                }
            }
            TagFold { id: tagColor; visible: false }
        }
        Text {
            visible: History.tags.length >= 20
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: qsTr("There are already 20 tags. Delete one to add another.")
            color: Theme.muted; font.pixelSize: 13
        }
        Text { visible: ed.error.length > 0; Layout.fillWidth: true; wrapMode: Text.Wrap; text: ed.error; color: Theme.danger; font.pixelSize: 13 }
        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            PrimaryButton { text: qsTr("Cancel"); secondary: true; onClicked: ed.close() }
            PrimaryButton {
                visible: ed.recordId >= 0
                text: qsTr("Done")
                onClicked: { History.setRecordTags(ed.recordId, ed.chosen); ed.close() }
            }
        }
    }
}
