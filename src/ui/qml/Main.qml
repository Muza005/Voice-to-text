import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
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
