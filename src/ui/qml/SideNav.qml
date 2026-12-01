import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// Side panel of Settings and History (canvas aside): back button and title, sections with a
// highlight that slides on a spring, extra content, "Свернуть панель" at the bottom.
// 250 px open (268 in History), 70 px collapsed.
Rectangle {
    id: nav
    property string title
    property var items: []            // [{ id, label, icon, count? }]
    property string current
    property int openWidth: 250
    property bool open: true
    default property alias extra: extraBox.data
    signal picked(string id)
    signal back()

    implicitWidth: open ? openWidth : 70
    // While the panel folds, the buttons slide away under a still cursor and Qt keeps them
    // "hovered" (a stuck grey square). Hover is off for the fold and comes back after it.
    property bool hoverOk: true
    onOpenChanged: { hoverOk = false; hoverBack.restart() }
    Timer { id: hoverBack; interval: 560; onTriggered: nav.hoverOk = true }
    Behavior on implicitWidth { NumberAnimation { duration: 500; easing.type: Easing.OutBack; easing.overshoot: 0.9 } }
    color: Theme.side
    clip: true
    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.border }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 14
        anchors.bottomMargin: 20
        spacing: 4

        RowLayout {
            Layout.preferredHeight: 48
            Layout.bottomMargin: 10
            spacing: 12
            AbstractButton {
                id: backBtn
                Layout.leftMargin: 6
                implicitWidth: 34; implicitHeight: 34
                hoverEnabled: nav.hoverOk
                onClicked: nav.back()
                Accessible.name: qsTr("Back to the editor")
                ToolTip.visible: hovered; ToolTip.delay: 600; ToolTip.text: Accessible.name
                background: Rectangle { radius: 10; color: backBtn.hovered ? Theme.surface3 : Theme.surface2 }
                contentItem: Item { Icon { anchors.centerIn: parent; name: "arrow-left"; size: 16; color: Theme.text2 } }
            }
            Text {
                Layout.fillWidth: true
                text: nav.title
                color: Theme.text; font.pixelSize: 18; font.weight: Font.DemiBold
                elide: Text.ElideRight
                opacity: nav.open ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }
        }

        Item {
            id: list
            Layout.fillWidth: true
            implicitHeight: col.implicitHeight
            // The highlight moves between items on a spring (canvas data-ms-nav).
            Spring { id: hl; stiffness: 420; damping: 34; to: col.yOf(nav.current) }
            Rectangle {
                width: parent.width; height: 42; radius: 11
                y: hl.value
                color: Theme.surface3
                visible: col.yOf(nav.current) >= 0
            }
            Column {
                id: col
                width: parent.width
                spacing: 4
                function yOf(id) {
                    for (let i = 0; i < nav.items.length; ++i) if (nav.items[i].id === id) return i * 46
                    return -1
                }
                Repeater {
                    model: nav.items
                    AbstractButton {
                        id: it
                        required property var modelData
                        readonly property bool on: nav.current === modelData.id
                        width: col.width
                        height: 42
                        hoverEnabled: nav.hoverOk
                        onClicked: nav.picked(modelData.id)
                        Accessible.name: modelData.label
                        ToolTip.visible: hovered && !nav.open; ToolTip.text: modelData.label
                        background: Rectangle { radius: 11; color: !it.on && it.hovered ? Qt.alpha(Theme.surface3, 0.6) : "transparent" }
                        contentItem: RowLayout {
                            spacing: 12
                            Icon { Layout.leftMargin: 13; name: it.modelData.icon; size: 18; color: it.on ? Theme.text : Theme.muted }
                            Text {
                                Layout.fillWidth: true
                                text: it.modelData.label
                                color: it.on ? Theme.text : Theme.muted
                                font.pixelSize: 14; font.weight: it.on ? Font.DemiBold : Font.Medium
                                elide: Text.ElideRight
                                opacity: nav.open ? 1 : 0
                            }
                            Text {
                                Layout.rightMargin: 10
                                visible: it.modelData.count !== undefined
                                text: it.modelData.count ?? ""
                                color: Theme.muted; font.pixelSize: 12; font.features: { "tnum": 1 }
                                opacity: nav.open ? 1 : 0
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: extraBox
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: nav.open
            opacity: nav.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
        }
        Item { Layout.fillHeight: true; visible: !nav.open }

        AbstractButton {
            id: collapse
            Layout.fillWidth: true
            implicitHeight: 42
            hoverEnabled: nav.hoverOk
            onClicked: nav.open = !nav.open
            Accessible.name: nav.open ? qsTr("Collapse the panel") : qsTr("Expand the panel")
            background: Rectangle { radius: 11; color: collapse.hovered ? Qt.alpha(Theme.surface3, 0.6) : "transparent" }
            contentItem: RowLayout {
                spacing: 12
                Icon {
                    Layout.leftMargin: 13
                    name: "chevron-down"; size: 18; color: Theme.muted
                    rotation: nav.open ? 90 : -90
                    Behavior on rotation { NumberAnimation { duration: 450; easing.type: Easing.OutBack } }
                }
                Text { Layout.fillWidth: true; text: qsTr("Collapse the panel"); color: Theme.muted; font.pixelSize: 13; font.weight: Font.Medium; opacity: nav.open ? 1 : 0 }
            }
        }
    }
}
