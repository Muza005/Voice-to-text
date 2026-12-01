import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// Key input from the canvas (data-ms-springy): a rounded field with a round arrow button on the
// right. The key is hidden by dots. A wrong shape shakes the field and says why; a right one is
// saved to the system store and checked with OpenAI.
Rectangle {
    id: kf
    property string error: ""
    readonly property bool looksRight: /^sk-[A-Za-z0-9_\-]{20,}$/.test(input.text.trim())

    implicitHeight: 60
    radius: 30
    color: Theme.bg
    border.color: kf.error ? "#ff9f0a" : input.activeFocus ? Theme.accentText : Theme.border
    Behavior on border.color { enabled: !Theme.changing; ColorAnimation { duration: 200 } }
    transform: Translate { id: shakeT; x: 0 }

    function submit() {
        const k = input.text.trim()
        if (!k) { error = qsTr("Paste the key first"); shake.restart(); return }
        if (!looksRight) { error = qsTr("A key starts with sk- and is longer; check that it was pasted whole"); shake.restart(); return }
        error = ""
        Secrets.save(k)
        KeyCheck.check(k)
        input.clear()
    }

    SequentialAnimation {
        id: shake
        NumberAnimation { target: shakeT; property: "x"; to: -8; duration: 60 }
        NumberAnimation { target: shakeT; property: "x"; to: 7; duration: 70 }
        NumberAnimation { target: shakeT; property: "x"; to: -4; duration: 70 }
        NumberAnimation { target: shakeT; property: "x"; to: 0; duration: 90; easing.type: Easing.OutBack }
    }

    TextField {
        id: input
        anchors.left: parent.left
        anchors.right: go.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 22
        anchors.rightMargin: 10
        echoMode: TextInput.Password
        passwordCharacter: "•"
        placeholderText: Secrets.hasKey ? qsTr("Paste a new key sk-… to replace …%1").arg(Secrets.lastFour) : qsTr("Paste the key sk-…")
        placeholderTextColor: Theme.muted
        color: Theme.text
        font.pixelSize: 17
        background: null
        padding: 0
        onTextEdited: { kf.error = ""; KeyCheck.reset() }
        onAccepted: kf.submit()
    }
    AbstractButton {
        id: go
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 36; height: 36
        hoverEnabled: true
        enabled: KeyCheck.state !== KeyCheck.Checking
        onClicked: kf.submit()
        Accessible.name: qsTr("Check the key")
        ToolTip.visible: hovered; ToolTip.delay: 500; ToolTip.text: Accessible.name
        scale: pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
        background: Rectangle {
            radius: 18
            color: kf.looksRight ? Theme.accent : (Theme.dark ? "#5a5f68" : "#c9c5bc")
            Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 250 } }
        }
        contentItem: Item {
            Icon { anchors.centerIn: parent; name: "arrow-left"; rotation: 180; size: 16; color: kf.looksRight ? "white" : (Theme.dark ? "#1a1c20" : "#ffffff") }
        }
    }
    Text {
        anchors.top: parent.bottom
        anchors.topMargin: 6
        anchors.left: parent.left
        anchors.leftMargin: 22
        visible: kf.error.length > 0
        text: kf.error
        color: "#ff9f0a"
        font.pixelSize: 13
    }
}
