import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// Press and hold for 1.2 s, no confirmation dialog (SPEC 6). The fill grows while held and runs
// back on release; a short tap only nudges the label with a hint.
AbstractButton {
    id: hb
    property string label
    property string iconName
    property color fillColor: "#dc2626"
    property color tone: Theme.text
    property color borderColor: Theme.border
    property int holdMs: 1200
    signal activated()

    implicitHeight: 40
    implicitWidth: row.implicitWidth + 36
    hoverEnabled: true
    property real progress: 0
    property bool fired: false
    property bool hint: false

    NumberAnimation on progress {
        id: fillUp
        running: false
        to: 1
        duration: hb.holdMs * (1 - hb.progress)
        onFinished: if (hb.pressed && !hb.fired) { hb.fired = true; hb.activated() }
    }
    NumberAnimation on progress { id: fillDown; running: false; to: 0; duration: 250; easing.type: Easing.OutCubic }

    onPressed: { fired = false; fillDown.stop(); fillUp.duration = holdMs * (1 - progress); fillUp.start() }
    onReleased: {
        fillUp.stop()
        if (!fired && progress < 0.25) { hint = true; hintTimer.restart() }
        fillDown.start()
    }
    onCanceled: { fillUp.stop(); fillDown.start() }
    Timer { id: hintTimer; interval: 1600; onTriggered: hb.hint = false }

    background: Rectangle {
        radius: height / 2
        color: hb.hovered ? Qt.alpha(hb.fillColor, 0.10) : "transparent"
        border.color: hb.borderColor
        clip: true
        Rectangle {
            width: parent.width * hb.progress
            height: parent.height
            radius: parent.radius
            color: hb.fillColor
            opacity: 0.85
        }
    }
    contentItem: Item {
        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 8
            Icon { name: hb.iconName; size: 16; color: hb.progress > 0.5 ? "white" : hb.tone; visible: hb.iconName.length > 0 }
            Text {
                text: hb.hint ? qsTr("Hold to confirm") : hb.label
                color: hb.progress > 0.5 ? "white" : hb.tone
                font.pixelSize: 14; font.weight: Font.DemiBold
            }
        }
    }
    Accessible.name: label + ". " + qsTr("Press and hold")
}
