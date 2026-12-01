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
    Shortcut { sequence: "Escape"; enabled: win.page !== "main"; onActivated: win.page = "main" }

    header: Item {
        implicitHeight: 64
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 24
            anchors.rightMargin: 20
            spacing: 12
            Image { source: "qrc:/icons/app.svg"; sourceSize: Qt.size(56, 56); Layout.preferredWidth: 28; Layout.preferredHeight: 28 }
            Text { text: "Voice to text"; color: Theme.text; font.pixelSize: 19; font.weight: Font.DemiBold }
            Item { Layout.fillWidth: true }
            IconButton { iconName: "history"; tip: qsTr("History (in stage 4)"); enabled: false }
            IconButton {
                iconName: "settings"; tip: qsTr("Settings")
                active: win.page === "settings"
                onClicked: win.page = win.page === "settings" ? "main" : "settings"
            }
        }
    }

    // Pages cross-fade with a short rise, as on the canvas (Spring fade 420/32).
    Spring { id: pageT; stiffness: 420; damping: 32; to: win.page === "settings" ? 1 : 0 }

    MainPage {
        objectName: "mainPage"
        anchors.fill: parent
        opacity: 1 - pageT.value
        visible: opacity > 0.01
        transform: Translate { y: pageT.value * -8 }
        onOpenSettings: (section) => { settingsPage.section = section; win.page = "settings" }
    }
    SettingsPage {
        id: settingsPage
        objectName: "settingsPage"
        anchors.fill: parent
        opacity: pageT.value
        visible: opacity > 0.01
        transform: Translate { y: (1 - pageT.value) * 8 }
        onBack: win.page = "main"
    }
}
