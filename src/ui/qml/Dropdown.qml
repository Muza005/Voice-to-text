import QtQuick
import QtQuick.Controls.Basic
import VoiceToText.Core

// A plain themed drop-down list: model is [{ label, value }].
ComboBox {
    id: c
    property var value
    signal picked(var value)
    textRole: "label"
    valueRole: "value"
    implicitWidth: 260
    implicitHeight: 40
    currentIndex: {
        for (let i = 0; i < model.length; ++i) if (model[i].value === value) return i
        return 0
    }
    onActivated: (i) => picked(model[i].value)
    hoverEnabled: true

    // Canvas: 40 px, radius 10, the raised field colour.
    background: Rectangle {
        radius: 10
        color: c.hovered ? Qt.lighter(Theme.surface3, Theme.dark ? 1.12 : 0.98) : Theme.surface3
        border.color: c.visualFocus || c.popup.visible ? Theme.accentText : Theme.border
    }
    contentItem: Text {
        leftPadding: 14
        rightPadding: 34
        text: c.displayText
        color: Theme.text
        font.pixelSize: 14
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    indicator: Icon {
        x: c.width - width - 12
        anchors.verticalCenter: parent.verticalCenter
        name: "chevron-down"; size: 16; color: Theme.muted
        rotation: c.popup.visible ? 180 : 0
        Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }
    delegate: ItemDelegate {
        id: d
        required property var modelData
        required property int index
        width: ListView.view ? ListView.view.width : c.width
        height: 36
        highlighted: c.highlightedIndex === index
        contentItem: Text {
            text: d.modelData.label
            color: d.index === c.currentIndex ? Theme.accentText : Theme.text
            font.pixelSize: 14
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle { radius: 8; color: d.highlighted ? Theme.tint : "transparent" }
    }
    popup: Popup {
        y: c.height + 6
        width: c.width
        padding: 4
        implicitHeight: Math.min(list.contentHeight + 8, 320)
        contentItem: ListView {
            id: list
            clip: true
            implicitHeight: contentHeight
            model: c.popup.visible ? c.delegateModel : null
            currentIndex: c.highlightedIndex
        }
        background: Rectangle { radius: 14; color: Theme.menu; border.color: Theme.border2 }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.level === 0 ? 0 : 140 } }
    }
}
