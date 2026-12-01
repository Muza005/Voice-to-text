import QtQuick
import QtQuick.Controls.Basic
import VoiceToText.Core

// Square copy button: the icon turns into a check for two seconds after copying.
AbstractButton {
    id: cb
    property string textToCopy
    property int box: 38
    property bool copied: false
    signal copiedText()
    implicitWidth: box; implicitHeight: box
    hoverEnabled: true
    Accessible.name: copied ? qsTr("Copied") : qsTr("Copy")
    ToolTip.visible: hovered; ToolTip.delay: 600; ToolTip.text: qsTr("Copy")
    onClicked: { App.copy(textToCopy); copied = true; t.restart(); copiedText() }
    Timer { id: t; interval: 2000; onTriggered: cb.copied = false }
    background: Rectangle { radius: 10; color: cb.hovered ? Theme.tint : "transparent"; border.color: Theme.border }
    contentItem: Item {
        Icon { anchors.centerIn: parent; name: "copy"; size: 16; color: Theme.muted; opacity: cb.copied ? 0 : 1; scale: cb.copied ? 0.6 : 1
            Behavior on opacity { NumberAnimation { duration: 160 } } Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } } }
        Icon { anchors.centerIn: parent; name: "check"; size: 16; color: Theme.accentText; opacity: cb.copied ? 1 : 0; scale: cb.copied ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: 160 } } Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } } }
    }
}
