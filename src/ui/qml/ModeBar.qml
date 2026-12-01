import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// The mode card (canvas Main): modes on the left; for paraphrase the length slider 25–175 %,
// "Авто" and the strength; for translate and fix a short hint instead.
Rectangle {
    id: bar
    // Canvas: padding 12 16 10, radius 16, the surface colour.
    implicitHeight: 74
    radius: 16
    color: Theme.surface
    border.color: Theme.border

    readonly property bool para: Settings.mode === "paraphrase"

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 24

        Seg {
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
                anchors.verticalCenter: parent.verticalCenter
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

            // ---- paraphrase controls
            RowLayout {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                spacing: 14
                opacity: bar.para ? 1 : 0
                visible: opacity > 0
                enabled: bar.para
                transform: Translate { y: bar.para ? 0 : -6; Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.OutExpo } } }
                Behavior on opacity { SequentialAnimation { PauseAnimation { duration: bar.para ? 110 : 0 } NumberAnimation { duration: bar.para ? 240 : 130; easing.type: Easing.OutQuad } } }

                Text { text: qsTr("Length"); color: Theme.muted; font.pixelSize: 13; font.weight: Font.DemiBold }
                // Length slider with a scale under it (canvas jelly slider: 25–175 in steps of 5,
                // longer marks every 25, the passed part bright).
                Slider {
                    id: len
                    Layout.fillWidth: true
                    Layout.minimumWidth: 220
                    implicitHeight: 40
                    from: 25; to: 175; stepSize: 5; snapMode: Slider.SnapAlways
                    value: Settings.paraLength
                    enabled: !Settings.paraAuto
                    opacity: enabled ? 1 : 0.4
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    onMoved: Settings.paraLength = value
                    Accessible.name: qsTr("Length of the paraphrase, 100% is like the original")
                    topPadding: 4
                    bottomPadding: 18
                    background: Item {
                        x: len.leftPadding
                        y: len.topPadding + len.availableHeight / 2 - 3
                        width: len.availableWidth
                        height: 6
                        Rectangle { anchors.fill: parent; radius: 3; color: Theme.dark ? "#2a2f38" : "#dcd9d1" }
                        Rectangle { width: len.handle.x - len.leftPadding + len.handle.width / 2; height: 6; radius: 3; color: Theme.text }
                        Repeater {
                            model: 31
                            Rectangle {
                                required property int index
                                readonly property bool major: index % 5 === 0
                                x: index / 30 * (parent.width - 2)
                                y: 14
                                width: major ? 2 : 1
                                height: major ? 8 : 5
                                radius: 1
                                color: 25 + index * 5 <= len.value ? Theme.text : Theme.border2
                                opacity: major ? 1 : 0.8
                            }
                        }
                    }
                    handle: Rectangle {
                        x: len.leftPadding + len.visualPosition * (len.availableWidth - width)
                        y: len.topPadding + len.availableHeight / 2 - height / 2
                        width: 24; height: 24; radius: 12
                        color: "white"
                        border.color: Qt.rgba(0, 0, 0, 0.15)
                        scale: len.pressed ? 1.12 : len.hovered ? 1.05 : 1
                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 2 } }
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
                    Layout.alignment: Qt.AlignVCenter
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
                        Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 180 } }
                    }
                    contentItem: Item { Icon { anchors.centerIn: parent; name: "sparkles"; size: 17; color: autoBtn.checked ? "white" : Theme.muted } }
                }
                Seg {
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
