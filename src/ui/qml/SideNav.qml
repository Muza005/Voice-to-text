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
    property int bottomPad: 20               // History:69 uses 16 (D-056)
    // History:108-110: when folded, a "Filters" button opens the panel; a dot while filters are on (D-055)
    property bool filtersButton: false
    property bool filtersOn: false
    default property alias extra: extraBox.data
    signal picked(string id)
    signal back()

    // canvas data-ms-side: width on a 260/24 spring, the toggle turns and the title fades on
    // 300/22, labels come back one after another (0.06 s + 0.04 s each, 300/26, from 10 px left)
    Spring { id: wS; stiffness: 260; damping: 24; to: nav.open ? nav.openWidth : 70 }
    Spring { id: rS; stiffness: 300; damping: 22; to: nav.open ? 0 : 1 }
    implicitWidth: wS.value
    // While the panel folds, the buttons slide away under a still cursor and Qt keeps them
    // "hovered" (a stuck grey square). Hover is off for the fold and comes back after it.
    property bool hoverOk: true
    onOpenChanged: { hoverOk = false; hoverBack.restart() }
    Timer { id: hoverBack; interval: 560; onTriggered: nav.hoverOk = true }
    color: Theme.side
    clip: true
    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.border }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 14
        anchors.bottomMargin: nav.bottomPad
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
                opacity: Math.max(0, Math.min(1, 1 - rS.value * 2))
            }
        }

        Item {
            id: list
            Layout.fillWidth: true
            implicitHeight: col.implicitHeight
            // The highlight moves between items on a spring (canvas data-ms-nav).
            Spring { id: hl; stiffness: 380; damping: 28; to: col.yOf(nav.current) }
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
                        required property int index
                        LabelFade { id: lb; order: it.index }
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
                                opacity: lb.o
                                transform: Translate { x: (1 - lb.o) * -10 }
                            }
                            Text {
                                Layout.rightMargin: 10
                                visible: it.modelData.count !== undefined
                                text: it.modelData.count ?? ""
                                color: Theme.muted; font.pixelSize: 12; font.features: { "tnum": 1 }
                                opacity: lb.o
                                transform: Translate { x: (1 - lb.o) * -10 }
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
        AbstractButton {
            id: filtersBtn
            visible: !nav.open && nav.filtersButton
            Layout.fillWidth: true
            implicitHeight: 42
            hoverEnabled: nav.hoverOk
            onClicked: nav.open = true
            Accessible.name: qsTr("Filters")
            ToolTip.visible: hovered; ToolTip.text: Accessible.name
            scale: pressed ? 0.96 : 1
            PressBehavior on scale {}
            background: Rectangle { radius: 11; color: filtersBtn.hovered ? Qt.alpha(Theme.surface3, 0.6) : "transparent" }
            contentItem: Item {
                Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; name: "sliders-horizontal"; size: 18; color: Theme.muted }
                Rectangle { visible: nav.filtersOn; x: 28; y: 8; width: 7; height: 7; radius: 3.5; color: Theme.acc.soft; border.width: 1.5; border.color: Theme.side }
            }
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
                    rotation: 90 - 180 * rS.value        // turns over on the toggle spring
                }
                Text {
                    Layout.fillWidth: true; text: qsTr("Collapse the panel"); color: Theme.muted; font.pixelSize: 13; font.weight: Font.Medium
                    LabelFade { id: colLb; order: nav.items.length }
                    opacity: colLb.o
                    transform: Translate { x: (1 - colLb.o) * -10 }
                }
            }
        }
    }

    // A label's fade: gone at once when the panel folds, back in turn when it opens.
    component LabelFade: QtObject {
        id: lf
        property int order: 0
        readonly property real o: Math.max(0, Math.min(1, sp.value))
        // the target is set by hand only (D-094): first here, then on every open / fold
        property Spring sp: Spring { stiffness: 300; damping: 26 }
        Component.onCompleted: sp.to = nav.open ? 1 : 0
        property Timer t: Timer { interval: 60 + lf.order * 40; onTriggered: lf.sp.to = 1 }
        property Connections c: Connections {
            target: nav
            function onOpenChanged() { if (nav.open) { lf.sp.to = 0; lf.t.restart() } else { lf.t.stop(); lf.sp.to = 0 } }
        }
    }
}
