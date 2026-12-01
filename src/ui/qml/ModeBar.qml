import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// The mode card (canvas Main): modes on the left; for paraphrase the length slider 25–175 %,
// "Авто" and the strength; for translate and fix a short hint instead.
Rectangle {
    id: bar
    // Canvas: 81 px (padding 12 16 10 and a 1 px border), radius 16, the surface colour; the
    // contents hang from the top (align-items flex-start).
    implicitHeight: 81
    radius: 16
    color: Theme.surface
    border.color: Theme.border

    readonly property bool para: Settings.mode === "paraphrase"

    RowLayout {
        anchors.fill: parent
        anchors.topMargin: 13
        anchors.bottomMargin: 11
        anchors.leftMargin: 17
        anchors.rightMargin: 17
        spacing: 24

        Seg {
            Layout.alignment: Qt.AlignTop
            tabHeight: 40
            model: [
                { label: qsTr("Paraphrase"), value: "paraphrase" },
                { label: qsTr("Translate"), value: "translate" },
                { label: qsTr("Fix"), value: "fix" }
            ]
            value: Settings.mode
            onPicked: (v) => Settings.mode = v
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // ---- hint for translate and fix
            RowLayout {
                y: 0
                height: 50
                width: parent.width
                spacing: 10
                opacity: bar.para ? 0 : 1
                visible: opacity > 0
                transform: Translate { y: bar.para ? 6 : 0; Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.OutExpo } } }
                // The leaving row goes quickly, the coming one waits for it: they never show mixed.
                Behavior on opacity { SequentialAnimation { PauseAnimation { duration: bar.para ? 0 : 110 } NumberAnimation { duration: bar.para ? 130 : 240; easing.type: Easing.OutQuad } } }
                Icon { name: Settings.mode === "translate" ? "languages" : "check-check"; size: 18; color: Theme.accentText }
                Text {
                    Layout.fillWidth: true
                    text: Settings.mode === "translate" ? qsTr("The source language is detected by itself, choose the target on the right")
                                                        : qsTr("Spelling and punctuation only, the words and the meaning stay")
                    color: Theme.muted
                    font.pixelSize: 14
                    elide: Text.ElideRight
                }
            }

            // ---- paraphrase controls (canvas: aligned to the top, padding-top 9)
            RowLayout {
                y: 0
                width: parent.width
                spacing: 14
                opacity: bar.para ? 1 : 0
                visible: opacity > 0
                enabled: bar.para
                transform: Translate { y: bar.para ? 0 : -6; Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.OutExpo } } }
                Behavior on opacity { SequentialAnimation { PauseAnimation { duration: bar.para ? 110 : 0 } NumberAnimation { duration: bar.para ? 240 : 130; easing.type: Easing.OutQuad } } }

                // canvas: the row hangs from the top (padding-top 9), the label 32 px high like the rail
                Text {
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 9
                    Layout.preferredHeight: 32
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("Length"); color: Theme.muted; font.pixelSize: 13; font.weight: Font.DemiBold
                }
                JellySlider {
                    id: len
                    Layout.fillWidth: true
                    Layout.minimumWidth: 220
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 9
                    from: 25; to: 175; stepSize: 5; markStep: 5
                    majors: [25, 50, 75, 100, 125, 150, 175]
                    suffix: "%"
                    value: Settings.paraLength
                    enabled: !Settings.paraAuto
                    onMoved: (v) => Settings.paraLength = v
                    Accessible.name: qsTr("Length of the paraphrase, 100% is like the original")
                }
                Text {
                    Layout.preferredWidth: 40
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 9
                    Layout.preferredHeight: 32
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignRight
                    text: Settings.paraAuto ? qsTr("auto") : Settings.paraLength + "%"
                    color: Settings.paraAuto ? Theme.muted : Theme.text
                    font.pixelSize: 13; font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                AbstractButton {
                    id: autoBtn
                    implicitWidth: 32; implicitHeight: 32
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 9
                    hoverEnabled: true
                    checked: Settings.paraAuto
                    onClicked: Settings.paraAuto = !Settings.paraAuto
                    Accessible.name: qsTr("Auto: the length is chosen by meaning")
                    ToolTip.visible: hovered; ToolTip.delay: 500; ToolTip.text: Accessible.name
                    background: Rectangle {
                        radius: 9
                        color: autoBtn.checked ? Theme.accent : Theme.bg
                        border.color: autoBtn.checked ? Theme.accent : Theme.border
                        Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 180 } }
                    }
                    contentItem: Item { Icon { anchors.centerIn: parent; name: "sparkles"; size: 17; color: autoBtn.checked ? "white" : Theme.muted } }
                }
                Seg {
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 9
                    tabHeight: 26
                    outline: true
                    sidePad: 12
                    fontSize: 13
                    fontWeight: Font.Medium
                    model: [
                        { label: qsTr("Slightly"), value: "light" },
                        { label: qsTr("Noticeably"), value: "notable" },
                        { label: qsTr("Retell"), value: "retell" }
                    ]
                    value: Settings.paraStrength
                    onPicked: (v) => Settings.paraStrength = v
                }
            }
        }
    }
}
