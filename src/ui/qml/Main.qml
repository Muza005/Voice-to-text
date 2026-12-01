import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Controls.Basic as C
import QtQuick.Layouts
import QtQuick.Effects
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
        // intro: the header comes first (canvas --d 0 ms)
        opacity: mainPage.enterAt(0)
        transform: Translate { y: (1 - mainPage.enterAt(0)) * 10 }
        layer.enabled: mainPage.introBlur(0)
        layer.effect: MultiEffect { blurEnabled: true; blurMax: 12; blur: (1 - mainPage.enterAt(0)) * 0.5 }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 28
            anchors.rightMargin: 28
            spacing: 12
            Image { source: "image://appicon/" + Settings.accent; sourceSize: Qt.size(72, 72); Layout.preferredWidth: 36; Layout.preferredHeight: 36 }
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
                // a link on the canvas (Main:131): no hover fill, no press; it enters with the others
                // at 1.1 s, rising 10 px (D-025)
                opacity: visible ? mainPage.enterAt(1100) : 0
                transform: Translate { y: (1 - mainPage.enterAt(1100)) * 10 }
                background: Rectangle {
                    radius: 16
                    color: Theme.tint
                    border.color: Theme.accentText
                    clip: true
                    Rectangle {
                        id: shine
                        width: 80; height: parent.height
                        rotation: 0
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.28) }
                            GradientStop { position: 1; color: "transparent" }
                        }
                        SequentialAnimation on x {
                            running: updPill.visible && Motion.level >= 2
                            loops: Animation.Infinite
                            // @keyframes shine{0%{-120px}60%,100%{220px}} 3.2s ease-in-out
                            NumberAnimation { from: -120; to: 220; duration: 1920; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.42, 0, 0.58, 1, 1, 1] }
                            PauseAnimation { duration: 1280 }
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
        // Main:136-145: no hover fill, only the icon plays (D-005)
        background: null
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
    // ---- launch screen (canvas Splash, motion/sphere.js splash()): a big sphere grows in the middle
    // of the window, spells the app name, turns back into a sphere, flies onto the result pane's
    // sphere and lands on it; the window parts come in as it lands. Skipped below "Smooth".
    Sphere {
        id: splash
        // the whole window, header included (the canvas overlay is inset 0 on the screen)
        parent: C.Overlay.overlay
        anchors.fill: parent
        z: 60
        visible: false
        interactive: false
        text: "Voice to text"
        fontSize: 84
        color: Theme.accentText
    }
    // true from the start of the launch screen until its sphere hands over to the result pane:
    // the result pane keeps its own sphere hidden meanwhile, so only one sphere is seen (D-036)
    property bool splashRunning: false
    function startSplash() {
        if (Motion.level < 2 || win.page !== "main") return
        mainPage.intro = "hide"
        splashRunning = true
        splash.visible = true
        splash.control(true)
        splash.jump(splash.width / 2, splash.height / 2, 0)
        splashT.step = 0
        splashT.t0 = Date.now()
        splashT.restart()
    }
    function endSplash() {
        mainPage.resultSphere.adopt(splash.snapshot())
        splash.visible = false
        splash.control(false)
        splashRunning = false
        if (mainPage.intro === "hide") mainPage.intro = "run"
        splashT.step = 7
        splashT.stop()
    }
    Timer {
        id: splashT
        property int step: 0
        property real at: 0
        property double t0: 0
        interval: 16; repeat: true
        onTriggered: {
            // wall-clock time: a busy or throttled frame clock must not stretch the launch screen
            // (it covers the whole window while it runs)
            at = (Date.now() - t0) / 1000
            const W = splash.width, H = splash.height
            const big = Math.min(150, W * 0.13, H * 0.2)
            if (step === 0) step = 1
            if (step === 1 && at >= 0.45) { splash.moveTo(W / 2, H / 2, big, 90, 15); step = 2 }
            if (step === 2 && at >= 2.7) { splash.setMode(1); step = 3 }
            if (step === 3 && at >= 5.0) { splash.setMode(0); step = 4 }
            if (step === 4 && at >= 5.25) {
                const rs = mainPage.resultSphere
                const p = rs.mapToItem(splash, rs.width / 2, rs.height / 2)
                splash.moveTo(p.x, p.y, rs.restRadius(), 34, 11.5)
                step = 5; landAt = at + 1.3
            }
            if (step === 5 && at >= landAt && (splash.progress < 0.01 || at >= landAt + 1.5)) { mainPage.intro = "run"; step = 6; doneAt = at + 1.1 }
            if ((step === 6 && at >= doneAt) || at >= 12) win.endSplash()
        }
        property real landAt: 0
        property real doneAt: 0
    }
    // canvas Dust Delete: one layer over the whole window, cards hand it their picture
    property alias dust: dustLayer
    Dust { id: dustLayer; parent: win.contentItem; anchors.fill: parent; z: 1000 }
    MainPage {
        id: mainPage
        objectName: "mainPage"
        resultSphereHidden: win.splashRunning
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
