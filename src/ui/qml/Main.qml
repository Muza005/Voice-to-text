import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtMultimedia
import VoiceToText.Core

ApplicationWindow {
    id: win
    width: 1280
    height: 800
    minimumWidth: 960
    minimumHeight: 640
    visible: false
    title: "Voice to text"
    color: Theme.bg

    property string page: "main"   // main | settings

    onClosing: (close) => {
        if (Settings.closeToTray && App.trayAvailable) {
            close.accepted = false
            App.hideToTray()
        } else {
            App.quit()
        }
    }

    // Short sound at the start and end of a recording (SPEC 5), can be turned off.
    SoundEffect { id: startSound; source: "qrc:/sounds/start.wav"; volume: 0.6 }
    SoundEffect { id: stopSound; source: "qrc:/sounds/stop.wav"; volume: 0.6 }
    Connections {
        target: Dictation
        function onStarted() { if (Settings.sound) startSound.play(); App.setTrayRecording(true) }
        function onStateChanged() { if (Dictation.state === Dictation.Idle) App.setTrayRecording(false) }
        function onStopped() { if (Settings.sound) stopSound.play(); App.setTrayRecording(false) }
    }

    Indicator {
        mainShown: win.visible && win.visibility !== Window.Minimized
    }

    Shortcut { sequence: "Ctrl+,"; onActivated: win.page = win.page === "settings" ? "main" : "settings" }
    Shortcut { sequence: "Escape"; enabled: win.page === "settings"; onActivated: win.page = "main" }
    Shortcut { sequence: "Ctrl+H"; onActivated: win.page = win.page === "history" ? "main" : "history" }

    // App header (canvas Main): 36 px logo, the name, and text links to History and Settings.
    // Only the editor has it; History and Settings have their own side panel with a back button.
    header: Item {
        implicitHeight: win.page === "main" ? 76 : 0
        visible: implicitHeight > 0
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 28
            anchors.rightMargin: 28
            spacing: 12
            Image { source: "qrc:/icons/app.svg"; sourceSize: Qt.size(72, 72); Layout.preferredWidth: 36; Layout.preferredHeight: 36 }
            Text { text: "Voice to text"; color: Theme.text; font.pixelSize: 19; font.weight: Font.DemiBold; font.letterSpacing: -0.3 }
            // canvas: "Доступно обновление" pill with a light sweeping across it
            AbstractButton {
                id: updPill
                visible: Updates.latest.length > 0
                Layout.leftMargin: 8
                implicitHeight: 32
                implicitWidth: updRow.implicitWidth + 22
                hoverEnabled: true
                onClicked: updateDialog.openList(false)
                Accessible.name: updText.text
                scale: pressed ? 0.97 : 1
                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                opacity: visible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 400 } }
                background: Rectangle {
                    radius: 16
                    color: updPill.hovered ? Qt.alpha(Theme.accent, Theme.dark ? 0.3 : 0.16) : Theme.tint
                    border.color: Theme.accentText
                    clip: true
                    Rectangle {
                        id: shine
                        width: 80; height: parent.height
                        rotation: 0
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, Theme.dark ? 0.28 : 0.5) }
                            GradientStop { position: 1; color: "transparent" }
                        }
                        SequentialAnimation on x {
                            running: updPill.visible && Motion.level >= 2
                            loops: Animation.Infinite
                            NumberAnimation { from: -120; to: updPill.width + 40; duration: 1600; easing.type: Easing.InOutSine }
                            PauseAnimation { duration: 1600 }
                        }
                        x: -120
                    }
                }
                contentItem: Item {
                    RowLayout {
                        id: updRow
                        anchors.verticalCenter: parent.verticalCenter
                        x: 10
                        spacing: 8
                        Icon { name: "download"; size: 14; color: Theme.accentText }
                        Text { id: updText; text: qsTr("Update available %1").arg(Updates.latest); color: Theme.accentText; font.pixelSize: 12; font.weight: Font.DemiBold }
                    }
                }
            }
            Item { Layout.fillWidth: true }
            HeaderLink { iconName: "history"; label: qsTr("History"); onClicked: win.page = "history" }
            HeaderLink { iconName: "settings"; label: qsTr("Settings"); onClicked: win.page = "settings" }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
    }

    component HeaderLink: AbstractButton {
        id: hl
        property string iconName
        property string label
        implicitHeight: 44
        implicitWidth: hlRow.implicitWidth + 28
        hoverEnabled: true
        Accessible.name: label
        background: Rectangle { radius: 10; color: hl.hovered ? Theme.tint : "transparent"; Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 200 } } }
        contentItem: Item {
            RowLayout {
                id: hlRow
                anchors.centerIn: parent
                spacing: 8
                Icon { name: hl.iconName; size: 18; color: hl.hovered ? Theme.text : Theme.muted }
                Text { text: hl.label; color: hl.hovered ? Theme.text : Theme.muted; font.pixelSize: 14; font.weight: Font.Medium }
            }
        }
    }

    // Pages cross-fade with a short rise, as on the canvas (Spring fade 420/32).
    Spring { id: mainT; stiffness: 420; damping: 32; to: win.page === "main" ? 1 : 0 }
    Spring { id: setT; stiffness: 420; damping: 32; to: win.page === "settings" ? 1 : 0 }
    Spring { id: histT; stiffness: 420; damping: 32; to: win.page === "history" ? 1 : 0 }

    UpdateDialog { id: updateDialog; objectName: "updateDialog" }
    // canvas Dust Delete: one layer over the whole window, cards hand it their picture
    property alias dust: dustLayer
    Dust { id: dustLayer; parent: win.contentItem; anchors.fill: parent; z: 1000 }
    MainPage {
        id: mainPage
        objectName: "mainPage"
        anchors.fill: parent
        opacity: mainT.value
        visible: opacity > 0.01
        transform: Translate { y: (1 - mainT.value) * -8 }
        onOpenSettings: (section) => { settingsPage.section = section; win.page = "settings" }
    }
    SettingsPage {
        id: settingsPage
        objectName: "settingsPage"
        anchors.fill: parent
        opacity: setT.value
        visible: opacity > 0.01
        transform: Translate { y: (1 - setT.value) * 8 }
        onBack: win.page = "main"
        onOpenUpdates: (older) => updateDialog.openList(older)
    }
    HistoryPage {
        id: historyPage
        objectName: "historyPage"
        anchors.fill: parent
        opacity: histT.value
        visible: opacity > 0.01
        transform: Translate { y: (1 - histT.value) * 8 }
        onBack: win.page = "main"
        onOpenInEditor: (rec, version) => { mainPage.openRecord(rec, version); win.page = "main" }
    }
}
