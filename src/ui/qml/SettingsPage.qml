import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import VoiceToText.Core

// Stage 1 settings: "Основные", the OpenAI key and "О программе". Other sections come with
// the stages that need them.
Item {
    id: page
    signal back()
    property string section: "general"

    readonly property var sections: [
        { id: "general", label: qsTr("General"), icon: "sliders-horizontal" },
        { id: "voice", label: qsTr("Voice and microphone"), icon: "mic" },
        { id: "hotkeys", label: qsTr("Hotkeys"), icon: "keyboard" },
        { id: "history", label: qsTr("Copying and history"), icon: "history" },
        { id: "key", label: qsTr("OpenAI key"), icon: "key" },
        { id: "backup", label: qsTr("Backup"), icon: "database-backup" },
        { id: "about", label: qsTr("About"), icon: "circle-help" }
    ]
    readonly property var levelNames: [qsTr("Off"), qsTr("Partial"), qsTr("Smooth"), qsTr("Maximum")]

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 24
        anchors.bottomMargin: 24
        spacing: 24

        // Sidebar
        ColumnLayout {
            Layout.preferredWidth: 220
            Layout.fillHeight: true
            spacing: 4
            Repeater {
                model: page.sections
                delegate: AbstractButton {
                    id: nav
                    required property var modelData
                    readonly property bool on: page.section === modelData.id
                    Layout.fillWidth: true
                    implicitHeight: 40
                    hoverEnabled: true
                    onClicked: page.section = modelData.id
                    background: Rectangle { radius: 10; color: nav.on || nav.hovered ? Theme.tint : "transparent" }
                    contentItem: RowLayout {
                        spacing: 10
                        Item { Layout.preferredWidth: 4 }
                        Icon { name: nav.modelData.icon; size: 18; color: nav.on ? Theme.accentText : Theme.muted }
                        Text { text: nav.modelData.label; color: nav.on ? Theme.text : Theme.muted; font.pixelSize: 14; font.weight: Font.Medium; Layout.fillWidth: true }
                    }
                }
            }
            Item { Layout.fillHeight: true }
            PrimaryButton { text: qsTr("Back"); secondary: true; Layout.fillWidth: true; onClicked: page.back() }
        }

        ScrollView {

            ScrollBar.vertical: ThinScrollBar {}
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth

            ColumnLayout {
                width: Math.min(parent.width, 720)
                spacing: 16

                Text {
                    text: page.sections.find(s => s.id === page.section).label
                    color: Theme.text; font.pixelSize: 22; font.weight: Font.DemiBold
                }

                // ---------- General ----------
                Card {
                    visible: page.section === "general"
                    SettingRow {
                        title: qsTr("Theme")
                        Seg {
                            model: [{ label: qsTr("Light"), value: "light" }, { label: qsTr("Dark"), value: "dark" }, { label: qsTr("System"), value: "system" }]
                            value: Settings.theme
                            onPicked: (v) => Settings.theme = v
                        }
                    }
                    SettingRow {
                        title: qsTr("Accent colour")
                        Row {
                            spacing: 10
                            Repeater {
                                model: [["indigo", qsTr("Indigo")], ["coral", qsTr("Coral")], ["teal", qsTr("Teal")], ["plum", qsTr("Plum")]]
                                delegate: AbstractButton {
                                    id: sw
                                    required property var modelData
                                    readonly property bool on: Settings.accent === modelData[0]
                                    width: 32; height: 32
                                    Accessible.name: modelData[1]
                                    ToolTip.visible: hovered; ToolTip.text: modelData[1]; ToolTip.delay: 400
                                    hoverEnabled: true
                                    onClicked: Settings.accent = modelData[0]
                                    background: Rectangle {
                                        radius: 16
                                        color: "transparent"
                                        border.width: 2
                                        border.color: sw.on ? Theme.text : "transparent"
                                        Rectangle { anchors.centerIn: parent; width: 22; height: 22; radius: 11; color: Theme.accents[sw.modelData[0]].fill }
                                    }
                                }
                            }
                        }
                    }
                    SettingRow {
                        title: qsTr("Interface language")
                        Seg {
                            model: [{ label: qsTr("System"), value: "system" }, { label: "Русский", value: "ru" }, { label: "English", value: "en" }]
                            value: Settings.language
                            onPicked: (v) => Settings.language = v
                        }
                    }
                    SettingRow {
                        title: qsTr("Start with the system")
                        hint: qsTr("Starts hidden in the tray.")
                        ToggleSwitch { checked: Settings.autostart; onToggled: Settings.autostart = checked }
                    }
                    SettingRow {
                        title: qsTr("Close to tray")
                        hint: App.trayAvailable ? qsTr("The close button hides the window, hotkeys keep working.")
                                                : qsTr("This desktop has no tray, the window will be minimised instead.")
                        ToggleSwitch { checked: Settings.closeToTray; onToggled: Settings.closeToTray = checked }
                    }
                    SettingRow {
                        title: qsTr("Sound at start and end of recording")
                        ToggleSwitch { checked: Settings.sound; onToggled: Settings.sound = checked }
                    }
                    SettingRow {
                        title: qsTr("Recording indicator")
                        hint: qsTr("A small window in the top right corner while recording.")
                        ToggleSwitch { checked: Settings.recordingIndicator; onToggled: Settings.recordingIndicator = checked }
                    }
                    SettingRow {
                        divider: false
                        title: qsTr("Animations")
                        hint: Settings.animationLevel < 0
                              ? qsTr("Chosen for this computer: %1.").arg(page.levelNames[App.recommendedAnimationLevel])
                              : qsTr("Recommended for this computer: %1.").arg(page.levelNames[App.recommendedAnimationLevel])
                        Row {
                            spacing: 8
                            AbstractButton {
                                id: autoBtn
                                readonly property bool on: Settings.animationLevel < 0
                                height: 40; width: autoLabel.implicitWidth + 24
                                onClicked: Settings.animationLevel = on ? App.recommendedAnimationLevel : -1
                                Accessible.role: Accessible.CheckBox
                                Accessible.checked: on
                                background: Rectangle { radius: 11; color: autoBtn.on ? Theme.tint : "transparent"; border.color: autoBtn.on ? Theme.accentText : Theme.border }
                                contentItem: Text { id: autoLabel; text: qsTr("Auto"); color: autoBtn.on ? Theme.accentText : Theme.muted; font.pixelSize: 13; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                            }
                            Seg {
                                model: page.levelNames.map((n, i) => ({ label: n, value: i }))
                                value: App.animationLevel
                                onPicked: (v) => Settings.animationLevel = v
                            }
                        }
                    }
                }

                // ---------- Voice and microphone ----------
                Card {
                    visible: page.section === "voice"
                    SettingRow {
                        title: qsTr("Speech language")
                        hint: qsTr("Auto recognizes the language by itself. A fixed language is a little more accurate.")
                        Dropdown {
                            model: [{ label: qsTr("Auto"), value: "auto" }, { label: "Русский", value: "ru" }, { label: "English", value: "en" },
                                    { label: "Türkçe", value: "tr" }, { label: "Oʻzbekcha", value: "uz" }]
                            value: Settings.speechLanguage
                            onPicked: (v) => Settings.speechLanguage = v
                        }
                    }
                    SettingRow {
                        visible: Settings.speechLanguage === "uz"
                        title: qsTr("Uzbek alphabet")
                        Seg {
                            model: [{ label: "Lotin", value: "latin" }, { label: "Кирилл", value: "cyrillic" }]
                            value: Settings.uzScript
                            onPicked: (v) => Settings.uzScript = v
                        }
                    }
                    SettingRow {
                        title: qsTr("Microphone")
                        Dropdown {
                            id: micBox
                            property var mics: App.microphones()
                            model: mics.map(m => ({ label: m.id === "" ? qsTr("System default") : m.name, value: m.id }))
                            value: Settings.micId
                            onPicked: (v) => Settings.micId = v
                            onPressedChanged: if (pressed) mics = App.microphones()
                        }
                    }
                    SettingRow {
                        divider: false
                        title: qsTr("Part length")
                        hint: qsTr("Speech is sent in parts while you talk, so long recordings are ready sooner and nothing is lost if the connection drops.")
                        Seg {
                            model: [{ label: qsTr("30 s"), value: 30 }, { label: qsTr("1 min"), value: 60 },
                                    { label: qsTr("2 min"), value: 120 }, { label: qsTr("5 min"), value: 300 }]
                            value: Settings.chunkSeconds
                            onPicked: (v) => Settings.chunkSeconds = v
                        }
                    }
                }

                // ---------- Hotkeys ----------
                Card {
                    id: hkCard
                    visible: page.section === "hotkeys"
                    readonly property var defs: [
                        { id: "hold", title: qsTr("Hold to record"), on: Settings.holdOn, key: Settings.holdKey },
                        { id: "toggle", title: qsTr("Press to start and stop"), on: Settings.toggleOn, key: Settings.toggleKey },
                        { id: "show", title: qsTr("Show the window"), on: Settings.showOn, key: Settings.showKey }
                    ]
                    function othersOf(id) { return defs.filter(d => d.id !== id && d.on).map(d => ({ key: d.key, title: d.title })) }
                    HotkeyRow {
                        title: hkCard.defs[0].title
                        hint: qsTr("Recording goes on while the key is held")
                        on: Settings.holdOn; key: Settings.holdKey
                        others: hkCard.othersOf("hold")
                        onToggled: (v) => Settings.holdOn = v
                        onKeyPicked: (k) => Settings.holdKey = k
                    }
                    HotkeyRow {
                        title: hkCard.defs[1].title
                        hint: qsTr("One press starts, the next one stops")
                        on: Settings.toggleOn; key: Settings.toggleKey
                        others: hkCard.othersOf("toggle")
                        onToggled: (v) => Settings.toggleOn = v
                        onKeyPicked: (k) => Settings.toggleKey = k
                    }
                    HotkeyRow {
                        title: hkCard.defs[2].title
                        hint: qsTr("Open the program from anywhere")
                        on: Settings.showOn; key: Settings.showKey
                        others: hkCard.othersOf("show")
                        divider: false
                        onToggled: (v) => Settings.showOn = v
                        onKeyPicked: (k) => Settings.showKey = k
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        Layout.bottomMargin: 6
                        wrapMode: Text.Wrap
                        font.pixelSize: 13
                        color: Hotkeys.problem ? Theme.warning : Theme.muted
                        text: Hotkeys.problem ? Hotkeys.problem
                            : Hotkeys.mouseButtons ? qsTr("You can set a mouse button: click the key field and press a mouse side button.")
                            : Hotkeys.backend === "portal" ? qsTr("The desktop may ask once to allow these keys. You can change them later in the system settings too.")
                            : qsTr("The keys work in any window, even when this one is hidden.")
                    }
                }

                // ---------- Copying and history ----------
                Card {
                    visible: page.section === "history"
                    SettingRow {
                        title: qsTr("Copy automatically")
                        hint: qsTr("Text typed by hand is never copied or saved by itself.")
                    }
                    SettingRow {
                        title: qsTr("After voice recognition")
                        hint: qsTr("Dictation from a hotkey is always copied.")
                        ToggleSwitch { checked: Settings.autoCopyVoice; onToggled: Settings.autoCopyVoice = checked }
                    }
                    SettingRow {
                        title: qsTr("The result of paraphrase, translation or fix")
                        ToggleSwitch { checked: Settings.autoCopyResult; onToggled: Settings.autoCopyResult = checked }
                    }
                    SettingRow {
                        title: qsTr("Show the notice «Copied»")
                        ToggleSwitch { checked: Settings.copyToast; onToggled: Settings.copyToast = checked }
                    }
                    SettingRow {
                        title: qsTr("Save to history")
                        hint: qsTr("You can pick several. Paraphrase, translation and edits are saved as versions of the original record.")
                    }
                    SettingRow {
                        title: qsTr("After voice recognition")
                        ToggleSwitch { checked: Settings.saveAfterVoice; onToggled: Settings.saveAfterVoice = checked }
                    }
                    SettingRow {
                        title: qsTr("After paraphrase, translation or fix")
                        ToggleSwitch { checked: Settings.saveAfterProcess; onToggled: Settings.saveAfterProcess = checked }
                    }
                    SettingRow {
                        title: qsTr("After pressing «Copy»")
                        ToggleSwitch { checked: Settings.saveAfterCopy; onToggled: Settings.saveAfterCopy = checked }
                    }
                    SettingRow {
                        title: qsTr("In the history now")
                        hint: qsTr("The «Save» button always works. Up to 10 000 records are kept, the oldest go to the archive.")
                        Text { text: qsTr("%1 of 10 000").arg(History.activeCount.toLocaleString(Qt.locale(), "f", 0)); color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                    }
                    SettingRow {
                        divider: false
                        title: qsTr("Delete from the archive after")
                        Dropdown {
                            implicitWidth: 180
                            model: [{ label: qsTr("7 days"), value: 7 }, { label: qsTr("14 days"), value: 14 }, { label: qsTr("30 days"), value: 30 },
                                    { label: qsTr("90 days"), value: 90 }, { label: qsTr("Never"), value: 0 }]
                            value: Settings.archiveDays
                            onPicked: (v) => Settings.archiveDays = v
                        }
                    }
                }

                // ---------- Backup ----------
                Card {
                    visible: page.section === "backup"
                    SettingRow {
                        title: qsTr("Save the history to a file")
                        hint: qsTr("One JSON file with records, versions, tags, favourites and the archive.")
                        PrimaryButton { text: qsTr("Save…"); onClicked: exportDialog.open() }
                    }
                    SettingRow {
                        divider: false
                        title: qsTr("Restore from a file")
                        hint: qsTr("The current history is saved next to the program data first, so nothing is lost.")
                        PrimaryButton { text: qsTr("Restore…"); secondary: true; onClicked: importDialog.open() }
                    }
                    Text {
                        id: backupNote
                        Layout.fillWidth: true
                        Layout.bottomMargin: 14
                        visible: text.length > 0
                        wrapMode: Text.Wrap
                        font.pixelSize: 13
                        property bool bad: false
                        color: bad ? Theme.danger : Theme.accentText
                    }
                    FileDialog {
                        id: exportDialog
                        fileMode: FileDialog.SaveFile
                        defaultSuffix: "json"
                        nameFilters: [qsTr("Backup (*.json)")]
                        selectedFile: "file:///voicetotext-history-" + Qt.formatDate(new Date(), "yyyy-MM-dd") + ".json"
                        onAccepted: {
                            const err = History.exportUrl(selectedFile)
                            backupNote.bad = err.length > 0
                            backupNote.text = err || qsTr("Saved.")
                        }
                    }
                    FileDialog {
                        id: importDialog
                        nameFilters: [qsTr("Backup (*.json)")]
                        onAccepted: {
                            const err = History.restoreUrl(selectedFile)
                            backupNote.bad = err.length > 0
                            backupNote.text = err || qsTr("Restored. The previous history was saved as a file next to the program data.")
                        }
                    }
                }

                // ---------- OpenAI key ----------
                Card {
                    visible: page.section === "key"
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 16
                        Layout.bottomMargin: 16
                        spacing: 12
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: Theme.muted
                            font.pixelSize: 13
                            text: Secrets.hasKey ? qsTr("Saved key ends with %1. It is kept in the system password store.").arg(Secrets.lastFour)
                                                 : qsTr("Paste your key or the one you were sent. It is kept in the system password store.")
                        }
                        TextField {
                            id: keyField
                            Layout.fillWidth: true
                            implicitHeight: 44
                            echoMode: TextInput.Password
                            placeholderText: Secrets.hasKey ? "sk-…" + Secrets.lastFour : "sk-…"
                            placeholderTextColor: Theme.muted
                            color: Theme.text
                            font.pixelSize: 15
                            leftPadding: 14
                            onTextEdited: KeyCheck.reset()
                            onAccepted: saveBtn.clicked()
                            background: Rectangle { radius: 11; color: Theme.surface2; border.color: keyField.activeFocus ? Theme.accentText : Theme.border }
                        }
                        RowLayout {
                            spacing: 8
                            PrimaryButton {
                                id: saveBtn
                                text: qsTr("Save and check")
                                enabled: keyField.text.trim().length > 0 && KeyCheck.state !== KeyCheck.Checking
                                onClicked: { const k = keyField.text.trim(); Secrets.save(k); KeyCheck.check(k); keyField.clear() }
                            }
                            PrimaryButton {
                                text: qsTr("Check")
                                secondary: true
                                visible: Secrets.hasKey
                                enabled: KeyCheck.state !== KeyCheck.Checking
                                onClicked: KeyCheck.check(Secrets.key())
                            }
                            Item { Layout.fillWidth: true }
                            PrimaryButton {
                                text: qsTr("Remove key")
                                secondary: true; danger: true
                                visible: Secrets.hasKey
                                onClicked: { Secrets.clear(); KeyCheck.reset() }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            font.pixelSize: 13
                            visible: text.length > 0
                            color: KeyCheck.state === KeyCheck.Valid ? Theme.accentText
                                 : KeyCheck.state === KeyCheck.Checking ? Theme.muted
                                 : KeyCheck.state === KeyCheck.Offline ? Theme.warning : Theme.danger
                            text: Secrets.error.length > 0 ? qsTr("Password store error: %1").arg(Secrets.error)
                                : KeyCheck.state === KeyCheck.Checking ? qsTr("Checking the key…")
                                : KeyCheck.state === KeyCheck.Valid ? qsTr("The key works.")
                                : KeyCheck.state === KeyCheck.Invalid ? qsTr("OpenAI does not accept this key. Check that it was copied whole.")
                                : KeyCheck.state === KeyCheck.NoFunds ? qsTr("The key works, but the account has run out of money.")
                                : KeyCheck.state === KeyCheck.Offline ? qsTr("No connection to OpenAI. Check the internet and try again.")
                                : KeyCheck.state === KeyCheck.Failed ? qsTr("OpenAI answered with an error. Try again later.")
                                : ""
                        }
                    }
                }

                // ---------- About ----------
                Card {
                    visible: page.section === "about"
                    SettingRow {
                        divider: false
                        title: qsTr("Voice to text %1").arg(App.version)
                        hint: qsTr("Update checks arrive in stage 5.")
                        PrimaryButton { text: qsTr("Check now"); secondary: true; enabled: false }
                    }
                }
            }
        }
    }

    component Card: Rectangle {
        default property alias rows: col.data
        Layout.fillWidth: true
        implicitHeight: col.implicitHeight
        radius: Theme.radius
        color: Theme.surface
        border.color: Theme.border
        ColumnLayout {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 0
        }
    }
}
