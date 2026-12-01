import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// The mode card (canvas Main): modes on the left; for paraphrase the length slider 25–175 %,
// "Авто" and the strength; for translate and fix a short hint instead.
Rectangle {
    id: bar
    implicitHeight: 64
    radius: 16
    color: Theme.surface
    border.color: Theme.border

    readonly property bool para: Settings.mode === "paraphrase"

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 16
        spacing: 24

        Seg {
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
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                spacing: 10
                opacity: bar.para ? 0 : 1
                visible: opacity > 0
                transform: Translate { y: bar.para ? 6 : 0; Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.OutExpo } } }
                Behavior on opacity { NumberAnimation { duration: 300 } }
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

            // ---- paraphrase controls
            RowLayout {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                spacing: 14
                opacity: bar.para ? 1 : 0
                visible: opacity > 0
                enabled: bar.para
                transform: Translate { y: bar.para ? 0 : -6; Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.OutExpo } } }
                Behavior on opacity { NumberAnimation { duration: 300 } }

                Text { text: qsTr("Length"); color: Theme.muted; font.pixelSize: 13; font.weight: Font.DemiBold }
                Slider {
                    id: len
                    Layout.fillWidth: true
                    Layout.minimumWidth: 160
                    from: 25; to: 175; stepSize: 5; snapMode: Slider.SnapAlways
                    value: Settings.paraLength
                    enabled: !Settings.paraAuto
                    opacity: enabled ? 1 : 0.4
                    onMoved: Settings.paraLength = value
                    Accessible.name: qsTr("Length of the paraphrase, 100% is like the original")
                    background: Item {
                        x: len.leftPadding; y: len.topPadding + len.availableHeight / 2 - 2
                        width: len.availableWidth; height: 4
                        Rectangle { anchors.fill: parent; radius: 2; color: Theme.track }
                        // 100 % mark
                        Rectangle { x: (100 - 25) / 150 * parent.width - 1; y: -4; width: 2; height: 12; radius: 1; color: Theme.border2 }
                        Rectangle { width: len.visualPosition * parent.width; height: 4; radius: 2; color: Theme.accent }
                    }
                    handle: Rectangle {
                        x: len.leftPadding + len.visualPosition * (len.availableWidth - width)
                        y: len.topPadding + len.availableHeight / 2 - height / 2
                        width: 18; height: 18; radius: 9
                        color: "white"
                        border.color: Theme.accent
                        border.width: 2
                        scale: len.pressed ? 1.15 : 1
                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                    }
                }
                Text {
                    Layout.preferredWidth: 44
                    horizontalAlignment: Text.AlignRight
                    text: Settings.paraAuto ? qsTr("auto") : Settings.paraLength + "%"
                    color: Settings.paraAuto ? Theme.muted : Theme.text
                    font.pixelSize: 13; font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                AbstractButton {
                    id: autoBtn
                    implicitWidth: 32; implicitHeight: 32
                    hoverEnabled: true
                    checkable: true
                    checked: Settings.paraAuto
                    onToggled: Settings.paraAuto = checked
                    Accessible.name: qsTr("Auto: the length is chosen by meaning")
                    ToolTip.visible: hovered; ToolTip.delay: 500; ToolTip.text: Accessible.name
                    background: Rectangle {
                        radius: 9
                        color: autoBtn.checked ? Theme.accent : Theme.bg
                        border.color: autoBtn.checked ? Theme.accent : Theme.border
                        Behavior on color { ColorAnimation { duration: 180 } }
                    }
                    contentItem: Item { Icon { anchors.centerIn: parent; name: "sparkles"; size: 17; color: autoBtn.checked ? "white" : Theme.muted } }
                }
                Seg {
                    tabHeight: 26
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
