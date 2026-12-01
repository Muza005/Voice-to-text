import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.Basic as C
import QtQuick.Layouts
import VoiceToText.Core

// "Доступны обновления" (canvas Update): every newer version with its notes, any of them can be
// installed straight away; while installing, four steps with the current one in white.
// Opened with rollback: true it lists the older versions instead.
Popup {
    id: dlg
    property bool rollback: false
    property string pick: ""
    readonly property var list: rollback ? Updates.older : Updates.versions
    readonly property bool busy: Updates.step >= 0

    function openList(older) {
        rollback = !!older
        pick = list.length > 0 ? list[0].version : ""
        open()
    }
    onListChanged: if (!busy && !list.some(v => v.version === pick)) pick = list.length > 0 ? list[0].version : ""

    parent: C.Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(612, parent ? parent.width - 80 : 612)
    padding: 26
    modal: true
    dim: true
    closePolicy: busy ? Popup.NoAutoClose : Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle { radius: 20; color: Theme.surface; border.color: Theme.border }
    C.Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
    // canvas modalIn: rises 16 px from 0.96 with a light overshoot, 0.34 s
    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.level === 0 ? 0 : 200 }
            NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: Motion.level === 0 ? 0 : 340; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
            NumberAnimation { target: body; property: "y"; from: 16; to: 0; duration: Motion.level === 0 ? 0 : 340; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        }
    }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: Motion.level === 0 ? 0 : 160 } }

    contentItem: Item {
        implicitHeight: body.implicitHeight
        ColumnLayout {
            id: body
            width: parent.width
            spacing: 18
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: dlg.rollback ? qsTr("Earlier versions") : qsTr("Updates available")
                    color: Theme.text; font.pixelSize: 20; font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: dlg.rollback
                          ? qsTr("You have version %1. The history is copied before the change, so an older version opens it safely.").arg(App.version)
                          : qsTr("You have version %1. Any newer version can be installed straight away, the ones in between are not needed.").arg(App.version)
                    color: Theme.muted; font.pixelSize: 14; lineHeight: 1.15
                }
            }
            // the versions
            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(versionsCol.implicitHeight, 330)
                contentHeight: versionsCol.implicitHeight
                clip: contentHeight > height
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ThinScrollBar {}
                ColumnLayout {
                    id: versionsCol
                    width: parent.width
                    spacing: 8
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: qsTr("Version to install")
                    Repeater {
                        model: dlg.list
                        AbstractButton {
                            id: vb
                            required property var modelData
                            required property int index
                            readonly property bool on: dlg.pick === modelData.version
                            Layout.fillWidth: true
                            implicitHeight: vCol.implicitHeight + 28
                            enabled: !dlg.busy
                            hoverEnabled: true
                            onClicked: dlg.pick = modelData.version
                            Accessible.role: Accessible.RadioButton
                            Accessible.checked: on
                            Accessible.name: qsTr("Version %1").arg(modelData.version)
                            scale: pressed ? 0.99 : 1
                            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                            background: Rectangle {
                                radius: 14
                                color: vb.on ? Qt.alpha(Theme.accent, 0.1) : vb.hovered ? Theme.surface3 : Theme.surface2
                                border.color: vb.on ? Theme.accentText : Theme.border
                                Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 220 } }
                                Behavior on border.color { enabled: !Theme.changing; ColorAnimation { duration: 220 } }
                            }
                            contentItem: Item {
                                // radio ring 18 px, dot 8 px
                                Rectangle {
                                    x: 16; y: 16
                                    width: 18; height: 18; radius: 9
                                    color: "transparent"
                                    border.width: 2
                                    border.color: vb.on ? Theme.accentText : (Theme.dark ? "#5a606b" : "#a8a49b")
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 8; height: 8; radius: 4
                                        color: Theme.accentText
                                        scale: vb.on ? 1 : 0
                                        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                                    }
                                }
                                ColumnLayout {
                                    id: vCol
                                    x: 48; y: 14
                                    width: parent.width - 48 - 16
                                    spacing: 6
                                    RowLayout {
                                        spacing: 10
                                        Text { text: qsTr("Version %1").arg(vb.modelData.version); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                                        Text { text: vb.modelData.date; color: Theme.muted; font.pixelSize: 12 }
                                        Rectangle {
                                            visible: !dlg.rollback && vb.index === 0
                                            radius: height / 2
                                            implicitHeight: newText.implicitHeight + 4
                                            implicitWidth: newText.implicitWidth + 16
                                            color: Qt.alpha(Theme.accent, 0.2)
                                            Text { id: newText; anchors.centerIn: parent; text: qsTr("new"); color: Theme.accentText; font.pixelSize: 11; font.weight: Font.DemiBold }
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        visible: text.length > 0
                                        wrapMode: Text.Wrap
                                        text: vb.modelData.notes
                                        color: Theme.text2; font.pixelSize: 13; lineHeight: 1.3
                                    }
                                }
                            }
                        }
                    }
                }
            }
            // what cannot be installed from here
            Text {
                visible: !Updates.canInstall
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Updates.kind === "aur"
                      ? qsTr("The program was installed from AUR: update it with pacman or your AUR helper.")
                      : qsTr("This copy was not installed from a package, so it cannot replace itself. Download the new version from GitHub.")
                color: Theme.muted; font.pixelSize: 13
            }
            // the steps
            ColumnLayout {
                visible: dlg.busy
                Layout.fillWidth: true
                spacing: 8
                Steps {
                    Layout.fillWidth: true
                    Layout.leftMargin: 30
                    Layout.rightMargin: 30
                    current: Updates.step
                    names: [qsTr("Download"), qsTr("Check"), qsTr("Install"), qsTr("Restart")]
                }
                Text {
                    Layout.fillWidth: true
                    text: [qsTr("Downloading version %1. %2%").arg(Updates.installing).arg(Math.round(Updates.progress * 100)),
                           qsTr("Checking the file."),
                           qsTr("Installing. History and settings are kept."),
                           qsTr("Restarting the program.")][Math.max(0, Updates.step)]
                    color: Theme.muted; font.pixelSize: 13
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Item { Layout.fillWidth: true }
                OutlineButton {
                    text: qsTr("Later")
                    enabled: !dlg.busy || Updates.step < 2
                    onClicked: { if (dlg.busy) Updates.cancel(); else dlg.close() }
                }
                PrimaryButton {
                    visible: Updates.canInstall
                    implicitHeight: 44
                    enabled: !dlg.busy && dlg.pick.length > 0
                    text: dlg.rollback ? qsTr("Install %1").arg(dlg.pick) : qsTr("Update to %1").arg(dlg.pick)
                    onClicked: Updates.install(dlg.pick)
                }
                PrimaryButton {
                    visible: !Updates.canInstall && Updates.kind !== "aur"
                    implicitHeight: 44
                    text: qsTr("Open GitHub")
                    onClicked: Qt.openUrlExternally("https://github.com/Muza005/Voice-to-text/releases")
                }
            }
        }
    }

    component OutlineButton: AbstractButton {
        id: ob
        implicitHeight: 44
        implicitWidth: obText.implicitWidth + 36
        hoverEnabled: true
        scale: pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
        background: Rectangle { radius: 12; color: ob.hovered ? Theme.surface3 : "transparent"; border.color: Theme.border2 }
        contentItem: Text { id: obText; text: ob.text; color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
    }

    // Four dots on a track (canvas ms-steps): done = accent with a tick, current = white, the rest grey.
    component Steps: Item {
        id: st
        property int current: 0
        property var names: []
        implicitHeight: 56
        readonly property real span: width - 28
        Spring { id: fillS; stiffness: 220; damping: 26; to: Math.max(0, Math.min(1, st.current / (st.names.length - 1))) }
        Rectangle { x: 14; y: 14; width: st.span; height: 4; radius: 2; color: Theme.border }
        Rectangle { x: 14; y: 14; width: st.span * fillS.value; height: 4; radius: 2; color: Theme.accent }
        Repeater {
            model: st.names
            Item {
                id: dot
                required property string modelData
                required property int index
                readonly property bool done: index < st.current
                readonly property bool cur: index === st.current
                x: 14 + st.span * index / (st.names.length - 1)
                Rectangle {
                    x: -16; y: 0
                    width: 32; height: 32; radius: 16
                    color: dot.done ? Theme.accent : dot.cur ? (Theme.dark ? "#ffffff" : Theme.text) : Theme.border
                    scale: dot.cur ? 1.06 : 1
                    Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 250 } }
                    Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
                    Text {
                        anchors.centerIn: parent
                        visible: !dot.done
                        text: dot.index + 1
                        color: dot.cur ? (Theme.dark ? "#18181b" : "#ffffff") : Theme.muted
                        font.pixelSize: 13; font.weight: Font.DemiBold
                    }
                    Icon { anchors.centerIn: parent; visible: dot.done; name: "check"; size: 15; color: "white" }
                }
                Text {
                    y: 40
                    anchors.horizontalCenter: parent.left
                    text: dot.modelData
                    color: dot.done || dot.cur ? Theme.text : Theme.muted
                    font.pixelSize: 12
                }
            }
        }
    }
}
