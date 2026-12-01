import QtQuick
import QtQuick.Controls.Basic
import VoiceToText.Core

// Square copy button: the icon turns into a check for two seconds after copying.
AbstractButton {
    id: cb
    property string textToCopy
    // or a function that gives the text at the moment of the click (no lookup while the list scrolls)
    property var textProvider: null
    property int box: 38
    property bool copied: false
    signal copiedText()
    implicitWidth: box; implicitHeight: box
    hoverEnabled: true
    Accessible.name: copied ? qsTr("Copied") : qsTr("Copy")
    ToolTip.visible: hovered; ToolTip.delay: 600; ToolTip.text: qsTr("Copy")
    onClicked: { App.copy(textProvider ? textProvider() : textToCopy); copied = true; t.restart(); copiedText() }
    Timer { id: t; interval: 2000; onTriggered: cb.copied = false }
    background: Rectangle { radius: 10; color: cb.hovered ? Theme.tint : "transparent"; border.color: Theme.border }
    contentItem: Item {
        CopyGlyph { anchors.centerIn: parent; size: 16; on: cb.copied; color: cb.hovered ? Theme.text : Theme.muted }
    }
}
