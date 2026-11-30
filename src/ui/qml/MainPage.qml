import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// Stage 1 skeleton of the main window: the real panes, modes and the action button arrive in
// stages 2 and 3. Text can already be typed and counted.
Item {
    id: page
    signal openSettings(string section)
    property string mode: "para"

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        anchors.bottomMargin: 24
        spacing: 16

        Seg {
            model: [
                { label: qsTr("Paraphrase"), value: "para" },
                { label: qsTr("Translate"), value: "tr" },
                { label: qsTr("Fix"), value: "fix" }
            ]
            value: page.mode
            onPicked: (v) => page.mode = v
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.surface
                border.color: input.activeFocus ? Theme.accentText : Theme.border
                Behavior on border.color { ColorAnimation { duration: 200 } }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8
                    RowLayout {
                        Text { text: qsTr("Your text"); color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: input.length.toLocaleString(Qt.locale(), "f", 0) + " / " + (100000).toLocaleString(Qt.locale(), "f", 0)
                            color: input.length > 100000 ? Theme.danger : Theme.muted
                            font.pixelSize: 12
                        }
                    }
                    ScrollView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        TextArea {
                            id: input
                            placeholderText: qsTr("Speak or paste text")
                            placeholderTextColor: Theme.muted
                            color: Theme.text
                            selectionColor: Theme.tint
                            selectedTextColor: Theme.text
                            wrapMode: TextArea.Wrap
                            font.pixelSize: 16
                            background: null
                            padding: 0
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.surface
                border.color: Theme.border
                Column {
                    anchors.centerIn: parent
                    spacing: 12
                    width: Math.min(parent.width - 48, 360)
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        color: Theme.muted
                        font.pixelSize: 14
                        text: Secrets.hasKey ? qsTr("The result will appear here.")
                                             : qsTr("Add your OpenAI key to start.")
                    }
                    PrimaryButton {
                        visible: Secrets.loaded && !Secrets.hasKey
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: qsTr("Open settings")
                        onClicked: page.openSettings("key")
                    }
                }
            }
        }
    }
}
