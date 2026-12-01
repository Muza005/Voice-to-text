import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// One-line message above the panes with up to two actions and a close cross.
Rectangle {
    id: n
    property string text
    property bool danger: false
    property string actionText
    property string secondText
    property string closeTip: qsTr("Close")
    property bool autoHide: true   // false when visibility is bound from outside
    property real introFade: 1     // the launch screen fades it in with the mode card
    opacity: introFade
    transform: Translate { y: (1 - n.introFade) * 10 }
    signal action()
    signal second()
    signal closed()

    function show(t, a, s) { text = t; actionText = a; secondText = s; visible = true }

    visible: false
    implicitHeight: 44
    radius: 12
    color: danger ? Qt.alpha(Theme.danger, Theme.dark ? 0.14 : 0.08) : Theme.tint
    border.color: danger ? Qt.alpha(Theme.danger, 0.35) : "transparent"

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 6
        spacing: 8
        Text {
            Layout.fillWidth: true
            text: n.text
            color: Theme.text
            font.pixelSize: 13
            elide: Text.ElideRight
        }
        Repeater {
            model: [ { t: n.actionText, f: () => n.action() }, { t: n.secondText, f: () => n.second() } ]
            AbstractButton {
                required property var modelData
                visible: modelData.t.length > 0
                hoverEnabled: true
                implicitHeight: 30
                implicitWidth: lbl.implicitWidth + 24
                onClicked: modelData.f()
                scale: pressed ? 0.96 : 1
                PressBehavior on scale {}
                background: Rectangle { radius: 9; color: parent.hovered ? Theme.tint : "transparent"; border.color: Theme.border2 }
                contentItem: Text { id: lbl; text: parent.modelData.t; color: Theme.accentText; font.pixelSize: 13; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
        }
        IconButton {
            iconName: "x"
            tip: n.closeTip
            implicitWidth: 32
            implicitHeight: 32
            onClicked: { if (n.autoHide) n.visible = false; n.closed() }
        }
    }
}
