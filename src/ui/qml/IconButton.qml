import QtQuick
import QtQuick.Controls.Basic

AbstractButton {
    id: b
    property string iconName
    property string tip
    property bool active: false
    implicitWidth: 38
    implicitHeight: 38
    hoverEnabled: true
    Accessible.name: tip
    ToolTip.visible: hovered && tip.length > 0
    ToolTip.delay: 600
    ToolTip.text: tip
    scale: pressed ? 0.94 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
    background: Rectangle {
        radius: 11
        color: b.active ? Theme.tint : b.hovered ? Theme.tint : "transparent"
        opacity: b.active || b.hovered ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
    }
    contentItem: Item {
        Icon {
            anchors.centerIn: parent
            name: b.iconName
            size: 19
            color: b.active || b.hovered ? Theme.accentText : Theme.muted
            opacity: b.enabled ? 1 : 0.4
        }
    }
}
