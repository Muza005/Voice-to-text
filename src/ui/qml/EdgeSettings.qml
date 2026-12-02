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
        // canvas: the jelly slider with marks every 20 px and numbers every 80
        JellySlider {
            id: size
            Layout.fillWidth: true
            Layout.topMargin: 16
            from: parent.lo; to: parent.hi; stepSize: 10; markStep: 20
            majors: parent.tallPanel ? [320, 400, 480, 560, 640] : [280, 360, 440, 520]
            nums: majors
            value: parent.tallPanel ? Settings.edgeWidth : Settings.edgeHeight
            onMoved: (v) => { if (parent.tallPanel) Settings.edgeWidth = v; else Settings.edgeHeight = v }
            onDraggingChanged: Edge.setPreview(dragging)
        }
        Text { Layout.fillWidth: true; wrapMode: Text.Wrap; text: qsTr("While you move the slider, a grey see-through panel of the real size is shown on the screen."); color: Theme.muted; font.pixelSize: 13 }
        Text { Layout.fillWidth: true; Layout.topMargin: 10; wrapMode: Text.Wrap; text: qsTr("The window hides smoothly when the cursor leaves it."); color: Theme.muted; font.pixelSize: 13 }
    }
    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
    // on and off, and "do not hide" (also in the panel's own menu)
    Repeater {
        model: [
            { label: qsTr("Panel at the screen edge"), hint: qsTr("Slides out when the cursor rests at the chosen edge"), key: "edgeOn" },
            { label: qsTr("Do not hide the panel"), hint: qsTr("Once out, it stays until you close it from its menu"), key: "panelPinned" }
        ]
        RowLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: 16
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { Layout.fillWidth: true; text: modelData.label; color: Theme.text; font.pixelSize: 15; font.weight: Font.Medium; wrapMode: Text.Wrap }
                Text { Layout.fillWidth: true; text: modelData.hint; color: Theme.muted; font.pixelSize: 13; wrapMode: Text.Wrap }
            }
            ToggleSwitch {
                checked: Settings[modelData.key]
                onFlip: (v) => Settings[modelData.key] = v
            }
        }
    }
}
