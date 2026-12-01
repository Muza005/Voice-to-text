import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// Settings > Screen edge (canvas SettingsEdge): pick a side or a corner on the screen picture,
// where a corner panel comes from, the delay, and the panel size with a live grey preview.
ColumnLayout {
    id: es
    spacing: 18
    readonly property var names: ({
        right: qsTr("Right edge"), left: qsTr("Left edge"), top: qsTr("Top edge"), bottom: qsTr("Bottom edge"),
        tr: qsTr("Top right corner"), tl: qsTr("Top left corner"), br: qsTr("Bottom right corner"), bl: qsTr("Bottom left corner")
    })
    readonly property bool corner: Settings.edgeSide.length === 2

    Text {
        visible: !Edge.available
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: Edge.problem
        color: Theme.warning; font.pixelSize: 13
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Text { text: qsTr("Slide out when the cursor rests on"); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
        Text {
            Layout.fillWidth: true; wrapMode: Text.Wrap
            text: qsTr("A side works along its whole length, a corner only at the very point. The panel slides out on the monitor whose edge is the outer one: the right edge belongs to the right monitor.")
            color: Theme.muted; font.pixelSize: 13; lineHeight: 1.15
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 32
        // The screen picture: four bars and four corner dots (canvas 276×156 screen).
        Item {
            implicitWidth: 314; implicitHeight: 194
            Rectangle {
                x: 19; y: 19; width: 276; height: 156; radius: 10
                color: Theme.dark ? "#101215" : "#f1efea"
                border.color: Theme.border2
                Text { anchors.centerIn: parent; text: qsTr("Screen"); color: Theme.muted; font.pixelSize: 12 }
            }
            Repeater {
                model: [
                    { id: "top", x: 57, y: 4, w: 200, h: 8, r: 4 }, { id: "bottom", x: 57, y: 182, w: 200, h: 8, r: 4 },
                    { id: "left", x: 4, y: 47, w: 8, h: 100, r: 4 }, { id: "right", x: 302, y: 47, w: 8, h: 100, r: 4 },
                    { id: "tl", x: 1, y: 1, w: 22, h: 22, r: 11 }, { id: "tr", x: 291, y: 1, w: 22, h: 22, r: 11 },
                    { id: "bl", x: 1, y: 171, w: 22, h: 22, r: 11 }, { id: "br", x: 291, y: 171, w: 22, h: 22, r: 11 }
                ]
                AbstractButton {
                    id: zone
                    required property var modelData
                    readonly property bool on: Settings.edgeSide === modelData.id
                    x: modelData.x; y: modelData.y; width: modelData.w; height: modelData.h
                    hoverEnabled: true
                    onClicked: Settings.edgeSide = modelData.id
                    Accessible.name: es.names[modelData.id]
                    ToolTip.visible: hovered; ToolTip.delay: 400; ToolTip.text: es.names[modelData.id]
                    scale: pressed ? 0.9 : 1
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                    background: Rectangle {
                        radius: zone.modelData.r
                        color: zone.on ? Theme.acc.soft : zone.hovered ? Theme.muted : Theme.border2
                        Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 200 } }
                    }
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                textFormat: Text.StyledText
                text: qsTr("Chosen:") + " <b>" + es.names[Settings.edgeSide] + "</b>"
                color: Theme.text; font.pixelSize: 15
            }
            Text { visible: es.corner; text: qsTr("Where the window comes from"); color: Theme.muted; font.pixelSize: 13 }
            Seg {
                visible: es.corner
                tabHeight: 36; sidePad: 14; fontSize: 13
                squash: true
                model: [
                    { label: Settings.edgeSide.endsWith("r") ? qsTr("From the right edge") : qsTr("From the left edge"), value: "side" },
                    { label: Settings.edgeSide.startsWith("t") ? qsTr("From the top") : qsTr("From the bottom"), value: "end" }
                ]
                value: Settings.edgeFrom
                onPicked: (v) => Settings.edgeFrom = v
            }
        }
    }
    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
    RowLayout {
        Layout.fillWidth: true
        Text { Layout.fillWidth: true; text: qsTr("Delay before sliding out"); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
        Dropdown {
            implicitWidth: 120
            model: [{ label: qsTr("0.3 s"), value: 300 }, { label: qsTr("0.5 s"), value: 500 }, { label: qsTr("1 s"), value: 1000 }]
            value: Settings.edgeDelay
            onPicked: (v) => Settings.edgeDelay = v
        }
    }
    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        readonly property bool tallPanel: Edge.tall
        readonly property int lo: tallPanel ? 320 : 280
        readonly property int hi: tallPanel ? 640 : 520
        RowLayout {
            Text { Layout.fillWidth: true; text: parent.parent.tallPanel ? qsTr("Panel width") : qsTr("Panel height"); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
            Text { text: (parent.parent.tallPanel ? Settings.edgeWidth : Settings.edgeHeight) + " px"; color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
        }
        Slider {
            id: size
            Layout.fillWidth: true
            Layout.topMargin: 16
            from: parent.lo; to: parent.hi; stepSize: 10; snapMode: Slider.SnapAlways
            value: parent.tallPanel ? Settings.edgeWidth : Settings.edgeHeight
            onMoved: { if (parent.tallPanel) Settings.edgeWidth = value; else Settings.edgeHeight = value }
            onPressedChanged: Edge.setPreview(pressed)
            implicitHeight: 30
            leftPadding: 0; rightPadding: 0
            background: Rectangle {
                x: size.leftPadding; y: size.topPadding + size.availableHeight / 2 - 3
                width: size.availableWidth; height: 6; radius: 3
                color: Theme.dark ? "#2a2f38" : "#dcd9d1"
                Rectangle { width: size.handle.x - size.leftPadding + size.handle.width / 2; height: 6; radius: 3; color: Theme.text }
            }
            handle: Rectangle {
                x: size.leftPadding + size.visualPosition * (size.availableWidth - width)
                y: size.topPadding + size.availableHeight / 2 - height / 2
                width: 24; height: 24; radius: 12; color: "white"; border.color: Qt.rgba(0, 0, 0, 0.15)
                scale: size.pressed ? 1.12 : 1
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
            }
        }
        // the scale: a mark every 20 px, numbers every 80 (canvas)
        Item {
            Layout.fillWidth: true
            implicitHeight: 28
            readonly property int n: (parent.hi - parent.lo) / 20
            Repeater {
                model: parent.n + 1
                Item {
                    required property int index
                    readonly property int v: parent.parent.lo + index * 20
                    readonly property bool major: (v - parent.parent.lo) % 80 === 0
                    x: 12 + index / parent.n * (parent.width - 24)
                    Rectangle { x: -0.5; width: major ? 2 : 1.5; height: major ? 7 : 4; color: major || v <= size.value ? Theme.text : Theme.border2 }
                    Text { visible: parent.major; y: 12; anchors.horizontalCenter: parent.left; text: parent.v; color: Theme.muted; font.pixelSize: 11 }
                }
            }
        }
        Text { Layout.fillWidth: true; wrapMode: Text.Wrap; text: qsTr("While you move the slider, a grey see-through panel of the real size is shown on the screen."); color: Theme.muted; font.pixelSize: 13 }
        Text { Layout.fillWidth: true; Layout.topMargin: 10; wrapMode: Text.Wrap; text: qsTr("The window hides smoothly when the cursor leaves it."); color: Theme.muted; font.pixelSize: 13 }
    }
}
