import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import VoiceToText.Core

// Main window. Stage 2: the left pane dictates (button, wave, timer, part strip, audio files,
// recovery of unrecognized recordings). Modes and the result pane get their work in stage 3.
Item {
    id: page
    signal openSettings(string section)
    property string mode: "para"

    readonly property bool recording: Dictation.state === Dictation.Recording
    readonly property bool finishing: Dictation.state === Dictation.Finishing || AudioFiles.busy
    readonly property real sec: Dictation.elapsedMs / 1000
    // 10:00 yellow, 14:00 red (SPEC 5).
    readonly property string lvl: sec >= 840 ? "red" : sec >= 600 ? "yellow" : "ok"
    readonly property color lvlColor: lvl === "red" ? "#ef4444" : lvl === "yellow" ? "#f59e0b" : Theme.accentText

    function mmss(s) {
        s = Math.floor(s)
        return String(Math.floor(s / 60)).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0")
    }
    function keyHint() {
        const h = Settings.holdOn ? Settings.holdKey : "", t = Settings.toggleOn ? Settings.toggleKey : ""
        if (h && t) return qsTr("Hold %1 or press %2 in any window. You can also drop an audio file here.").arg(h).arg(t)
        if (h || t) return qsTr("Press %1 in any window. You can also drop an audio file here.").arg(h || t)
        return qsTr("You can also drop an audio file here.")
    }
    function deliver(text, source) {
        if (!text) return
        // New text goes after what is already there, on a new line if that ends a sentence.
        const cur = input.text
        const glue = cur.length === 0 ? "" : /[.!?…]\s*$/.test(cur) ? "\n" : /\s$/.test(cur) ? "" : " "
        input.text = cur + glue + text
        input.cursorPosition = input.length
        // Dictation from a hotkey is copied at once; the window stays where it is (SPEC 5).
        if (source === "hotkey") App.copy(text)
    }

    Connections {
        target: Dictation
        function onFinished(text, source) { page.deliver(text, source) }
    }
    Connections {
        target: AudioFiles
        function onFailed(reason) { fileNotice.show(reason, "", "") }
    }

    FileDialog {
        id: fileDialog
        title: qsTr("Choose an audio file")
        nameFilters: [qsTr("Audio (*.mp3 *.wav *.m4a *.ogg *.opus *.flac *.webm *.aac)"), qsTr("All files (*)")]
        onAccepted: AudioFiles.read(selectedFile)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        anchors.bottomMargin: 24
        spacing: 16

        Seg {
            model: [
                { label: qsTr("Paraphrase"), value: "para" },
                { label: qsTr("Translate"), value: "tr" },
                { label: qsTr("Fix"), value: "fix" }
            ]
            value: page.mode
            onPicked: (v) => page.mode = v
        }

        // Problems and leftovers: one line above the panes, with the action that fixes them.
        Notice {
            id: fileNotice
            Layout.fillWidth: true
            danger: true
        }
        Notice {
            id: problemNotice
            Layout.fillWidth: true
            readonly property int p: Dictation.problem
            autoHide: false
            visible: p !== Dictation.NoProblem
            danger: true
            text: p === Dictation.NoKey ? qsTr("Add your OpenAI key to dictate.")
                : p === Dictation.BadKey ? qsTr("OpenAI did not accept the key. The recording is kept.")
                : p === Dictation.NoFunds ? qsTr("The OpenAI account is out of money. The recording is kept.")
                : p === Dictation.Offline ? qsTr("No connection to OpenAI. The recording is kept, you can recognize it later.")
                : p === Dictation.MicError ? qsTr("The microphone is not available. Check it in Settings.")
                : qsTr("OpenAI could not recognize the recording. It is kept.")
            actionText: p === Dictation.NoKey || p === Dictation.BadKey ? qsTr("Open settings")
                      : p === Dictation.MicError ? qsTr("Microphone") : ""
            onAction: page.openSettings(p === Dictation.MicError ? "voice" : "key")
            onClosed: Dictation.clearProblem()
        }
        Repeater {
            model: page.recording || page.finishing ? [] : Dictation.pendingSessions
            Notice {
                required property var modelData
                Layout.fillWidth: true
                visible: true
                text: qsTr("There is an unrecognized recording from %1, %2 long. Recognize it?")
                        .arg(Qt.formatDateTime(modelData.created, "d MMM HH:mm"))
                        .arg(page.mmss(modelData.durationMs / 1000))
                actionText: qsTr("Recognize")
                secondText: qsTr("Delete")
                closeTip: qsTr("Later")
                onAction: Dictation.recognizePending(modelData.id)
                onSecond: Dictation.deletePending(modelData.id)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16

            Rectangle {
                id: leftPane
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.surface
                border.color: input.activeFocus || drop.containsDrag ? Theme.accentText : Theme.border
                Behavior on border.color { ColorAnimation { duration: 200 } }

                DropArea {
                    id: drop
                    anchors.fill: parent
                    onDropped: (d) => { if (d.hasUrls && !page.recording && !page.finishing) AudioFiles.read(d.urls[0]) }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: false
                        Layout.margins: 16
                        Layout.bottomMargin: 4
                        Text { text: qsTr("Your text"); color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: input.length.toLocaleString(Qt.locale(), "f", 0) + " / " + (100000).toLocaleString(Qt.locale(), "f", 0)
                            color: input.length > 100000 ? Theme.danger : Theme.muted
                            font.pixelSize: 12
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.leftMargin: 16
                        Layout.rightMargin: 16
                        ScrollView {
                            anchors.fill: parent
                            TextArea {
                                id: input
                                objectName: "dictationInput"
                                color: Theme.text
                                selectionColor: Theme.tint
                                selectedTextColor: Theme.text
                                wrapMode: TextArea.Wrap
                                font.pixelSize: 16
                                background: null
                                padding: 0
                                topPadding: 8
                                bottomPadding: 10
                            }
                        }
                        // Empty field: a live wave and the hint, as on the canvas.
                        Column {
                            id: emptyHint
                            anchors.centerIn: parent
                            spacing: 18
                            opacity: input.length === 0 && !input.activeFocus && !page.recording ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: 300 } }
                            VoiceWave {
                                width: 240; height: 32
                                anchors.horizontalCenter: parent.horizontalCenter
                                mode: "sim"
                                live: emptyHint.visible
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: qsTr("Speak or paste text")
                                color: Theme.muted
                                font.pixelSize: 14
                            }
                        }
                    }

                    // Recording row (88 px): button, then either the live layer or the idle hint.
                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: false
                        Layout.preferredHeight: 88
                        Layout.leftMargin: 14
                        Layout.rightMargin: 14
                        spacing: 14

                        AbstractButton {
                            id: recBtn
                            Layout.leftMargin: 6
                            implicitWidth: 54
                            implicitHeight: 54
                            enabled: !page.finishing
                            Accessible.name: page.recording ? qsTr("Stop recording") : qsTr("Start recording")
                            onClicked: Dictation.toggle("window")
                            scale: pressed ? 0.94 : 1
                            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                            background: Item {
                                // 6 px soft ring around the button (box-shadow 0 0 0 6px on the canvas).
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.width + 12; height: width; radius: width / 2
                                    color: page.recording ? Qt.rgba(220 / 255, 38 / 255, 38 / 255, 0.22) : Theme.tint
                                    Behavior on color { ColorAnimation { duration: 250 } }
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    radius: width / 2
                                    color: page.recording ? "#dc2626" : Theme.accent
                                    opacity: recBtn.enabled ? 1 : 0.5
                                    Behavior on color { ColorAnimation { duration: 250 } }
                                }
                            }
                            contentItem: Item {
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 14; height: 14; radius: 3
                                    color: "white"
                                    opacity: page.recording ? 1 : 0
                                    scale: page.recording ? 1 : 0.6
                                    Behavior on opacity { NumberAnimation { duration: 180 } }
                                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                                }
                                Icon {
                                    anchors.centerIn: parent
                                    name: "mic"; size: 24; color: "white"
                                    opacity: page.recording ? 0 : 1
                                    scale: page.recording ? 0.6 : 1
                                    Behavior on opacity { NumberAnimation { duration: 180 } }
                                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                                }
                            }
                        }

                        Item {
                            id: layers
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            // The two layers cross-fade in place, nothing moves the layout (canvas .recl).
                            readonly property bool showRec: page.recording || Dictation.state === Dictation.Finishing
                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 8
                                opacity: layers.showRec ? 1 : 0
                                visible: opacity > 0
                                transform: Translate { y: layers.showRec ? 0 : 6; Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.OutExpo } } }
                                Behavior on opacity { NumberAnimation { duration: 350 } }
                                Item { Layout.fillHeight: true }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 14
                                    VoiceWave {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 32
                                        live: page.recording
                                        color: page.lvlColor
                                        Behavior on color { ColorAnimation { duration: 400 } }
                                    }
                                    Text {
                                        textFormat: Text.StyledText
                                        text: "<font color='" + (page.lvl === "ok" ? Theme.text : page.lvlColor) + "'>"
                                              + page.mmss(page.sec) + "</font> <font color='" + Theme.muted + "'>/ 15:00</font>"
                                        font.pixelSize: 16
                                        font.weight: Font.DemiBold
                                        font.features: { "tnum": 1 }
                                    }
                                }
                                RecBar {
                                    Layout.fillWidth: true
                                    sec: page.sec
                                    seg: Settings.chunkSeconds
                                    color: page.lvlColor
                                    warn: page.lvl !== "ok"
                                    recognizedSec: {
                                        let ms = 0
                                        for (const c of Dictation.chunks) if (c.state === "done") ms = c.endMs
                                        return ms / 1000
                                    }
                                }
                                Item { Layout.fillHeight: true }
                            }
                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 2
                                opacity: layers.showRec ? 0 : 1
                                visible: opacity > 0
                                transform: Translate { y: layers.showRec ? -6 : 0; Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.OutExpo } } }
                                Behavior on opacity { NumberAnimation { duration: 350 } }
                                Item { Layout.fillHeight: true }
                                Text {
                                    text: AudioFiles.busy ? qsTr("Reading the audio file…") : qsTr("Press to dictate")
                                    color: Theme.text; font.pixelSize: 14; font.weight: Font.Medium
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: page.keyHint()
                                    color: Theme.muted; font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                Item { Layout.fillHeight: true }
                            }
                        }

                        AbstractButton {
                            id: upBtn
                            implicitWidth: 44
                            implicitHeight: 44
                            hoverEnabled: true
                            enabled: !page.recording && !page.finishing
                            Accessible.name: qsTr("Upload an audio file")
                            ToolTip.visible: hovered
                            ToolTip.delay: 600
                            ToolTip.text: qsTr("Upload an audio file")
                            onClicked: fileDialog.open()
                            background: Rectangle {
                                radius: 12
                                color: upBtn.hovered ? Theme.tint : "transparent"
                                border.color: Theme.border
                            }
                            contentItem: Item {
                                Icon { anchors.centerIn: parent; name: "upload"; size: 19; color: upBtn.hovered ? Theme.accentText : Theme.muted; opacity: upBtn.enabled ? 1 : 0.4 }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radius
                color: Theme.surface
                border.color: Theme.border
                Column {
                    anchors.centerIn: parent
                    spacing: 12
                    width: Math.min(parent.width - 48, 360)
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        color: Theme.muted
                        font.pixelSize: 14
                        text: Dictation.state === Dictation.Finishing ? qsTr("Recognizing speech…")
                            : Secrets.hasKey ? qsTr("The result will appear here.")
                            : qsTr("Add your OpenAI key to start.")
                    }
                    PrimaryButton {
                        visible: Secrets.loaded && !Secrets.hasKey
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: qsTr("Open settings")
                        onClicked: page.openSettings("key")
                    }
                }
            }
        }
    }
}
