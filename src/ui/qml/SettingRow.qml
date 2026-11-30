import QtQuick
import QtQuick.Layouts

// One line of a settings card: title and hint on the left, a control on the right.
Item {
    id: row
    property string title
    property string hint
    property bool divider: true
    default property alias control: slot.data
    implicitHeight: Math.max(texts.implicitHeight, slot.childrenRect.height) + 28
    Layout.fillWidth: true

    ColumnLayout {
        id: texts
        anchors.left: parent.left
        anchors.right: slot.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3
        Text { text: row.title; color: Theme.text; font.pixelSize: 14; font.weight: Font.Medium; Layout.fillWidth: true; wrapMode: Text.Wrap }
        Text { visible: row.hint.length > 0; text: row.hint; color: Theme.muted; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap }
    }
    Item {
        id: slot
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: childrenRect.width
        height: childrenRect.height
    }
    Rectangle { visible: row.divider; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
}
