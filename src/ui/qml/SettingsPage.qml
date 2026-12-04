import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// Settings, laid out as the canvas Settings board: side panel with sections, a 24 px title and
// cards (22 px padding, 16 px radius) on the right, as wide as the window allows.
Item {
    id: page
    signal back()
    property string section: "general"

    readonly property var sections: [
        { id: "general", label: qsTr("General"), icon: "sliders-horizontal" },
        { id: "voice", label: qsTr("Voice and microphone"), icon: "mic" },
        { id: "hotkeys", label: qsTr("Hotkeys"), icon: "keyboard" },
        { id: "edge", label: qsTr("Screen edge"), icon: "panel-right-open" },
        { id: "history", label: qsTr("Copying and history"), icon: "history" },
        { id: "key", label: qsTr("OpenAI key"), icon: "key" },
        { id: "usage", label: qsTr("Usage"), icon: "chart-column-increasing" },
        { id: "backup", label: qsTr("Backup"), icon: "database-backup" },
        { id: "about", label: qsTr("About"), icon: "circle-help" }
    ]
    readonly property var levelNames: [qsTr("Off"), qsTr("Partial"), qsTr("Smooth"), qsTr("Maximum")]
    readonly property var levelHints: [
        qsTr("Everything changes at once, no movement. The sphere and the wave stand still."),
        qsTr("Short transitions without springs. The sphere updates rarely, the wave is still."),
        qsTr("All transitions and springs, a lighter sphere and wave."),
        qsTr("Everything as designed: springs, a 1600-dot sphere, a live wave, icons.")
    ]

    RowLayout {
        anchors.fill: parent
        spacing: 0

        SideNav {
            Layout.fillHeight: true
            title: qsTr("Settings")
            items: page.sections
            current: page.section
            onPicked: (id) => page.section = id
            onBack: page.back()
        }

        Flickable {
            id: scroller
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: content.implicitHeight + 58
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ThinScrollBar {}

            ColumnLayout {
                id: content
                x: 40
                // Settings:33, :89: a section comes in with fadeUp .35s ease, 8 px (D-060)
                y: 22 + (1 - fu) * 8
                opacity: fu
                property real fu: 1
                NumberAnimation on fu { id: secFade; running: false; from: 0; to: 1; duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.25, 0.1, 0.25, 1, 1, 1] }
                Connections { target: page; function onSectionChanged() { if (Motion.level > 0) secFade.restart() } }
                // The cards take the whole width next to the side panel (no empty strip on the right).
                width: Math.min(scroller.width - 80, 1400)
                spacing: 18

                Text {
                    Layout.bottomMargin: 2
                    text: (page.sections.find(s => s.id === page.section) || page.sections[0]).label
                    color: Theme.text; font.pixelSize: 24; font.weight: 650   // Settings:89 (D-062)
                    font.letterSpacing: -0.24
                }

                // ================= General
                Card {
                    visible: page.section === "general"
                    spacing: 18
                    Line {
                        label: qsTr("Theme")
                        Seg {
                            tabHeight: 36; sidePad: 14; gap: 4; fontSize: 14
                            squash: true
                            model: [{ label: qsTr("Light"), value: "light" }, { label: qsTr("Dark"), value: "dark" }, { label: qsTr("System"), value: "system" }]
                            value: Settings.theme
                            onPicked: (v) => Settings.theme = v
                        }
                    }
                    Line {
                        label: qsTr("Accent colour")
                        Row {
                            spacing: 10
                            Repeater {
                                model: [["indigo", qsTr("Indigo")], ["coral", qsTr("Coral")], ["teal", qsTr("Teal")], ["plum", qsTr("Plum")]]
                                AbstractButton {
                                    id: sw
                                    required property var modelData
                                    readonly property bool on: Settings.accent === modelData[0]
                                    width: 36; height: 36
                                    hoverEnabled: true
                                    Accessible.name: modelData[1]
                                    // B-015: chosen on the press, and no tooltip popping up under the pointer meanwhile:
                                    // while the theme fades the frames are slow and a late tooltip could take the release
                                    ToolTip.visible: hovered && !pressed && !Theme.changing; ToolTip.text: modelData[1]; ToolTip.delay: 400
                                    onPressed: Settings.accent = modelData[0]
                                    scale: pressed ? 0.96 : 1
                                    PressBehavior on scale {}
                                    // 2 px ring, 3 px gap in the card colour, the colour inside (canvas).
                                    background: Rectangle {
                                        radius: 18
                                        color: Theme.accents[sw.modelData[0]].fill
                                        border.width: 2
                                        // Settings:105: the chosen one #eceef2, the others no ring (D-063)
                                        border.color: sw.on ? (Theme.dark ? "#eceef2" : "#18181b") : "transparent"
                                        Rectangle { anchors.fill: parent; anchors.margins: 2; radius: width / 2; color: "transparent"; border.width: 3; border.color: Theme.surface }
                                    }
                                }
                            }
                        }
                    }
                    Line {
                        label: qsTr("Interface language")
                        Dropdown {
                            implicitWidth: 170
                            model: [{ label: qsTr("System"), value: "system" }, { label: "Русский", value: "ru" }, { label: "English", value: "en" }]
                            value: Settings.language
                            onPicked: (v) => Settings.language = v
                        }
                    }
                }
                Card {
                    visible: page.section === "general"
                    topPad: 14; bottomPad: 14
                    spacing: 4
                    ToggleLine { label: qsTr("Start with the system"); hint: qsTr("Starts hidden in the tray"); checked: Settings.autostart; onToggled: (v) => Settings.autostart = v }
                    ToggleLine {
                        label: qsTr("Do not close, hide to the tray")
                        hint: App.trayAvailable ? qsTr("Like Telegram: the cross hides the window, the program keeps working")
                                                : qsTr("This desktop has no tray, the window will be minimised instead.")
                        checked: Settings.closeToTray; onToggled: (v) => Settings.closeToTray = v
                    }
                    ToggleLine { label: qsTr("Sound at start and end of recording"); hint: qsTr("A short quiet tone"); checked: Settings.sound; onToggled: (v) => Settings.sound = v }
                    ToggleLine {
                        label: qsTr("Recording indicator")
                        hint: Overlay.supported ? qsTr("A small pill in the top right corner, it can be dragged")
                                                : qsTr("This desktop cannot show it; the tray icon turns red instead")
                        divider: false
                        checked: Settings.recordingIndicator; onToggled: (v) => Settings.recordingIndicator = v
                    }
                }
                Card {
                    visible: page.section === "general"
                    spacing: 14
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: qsTr("Animations"); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: qsTr("How much movement the interface has. When the window is minimised or in the tray, animations stop and cost nothing.")
                            color: Theme.muted; font.pixelSize: 13; lineHeight: 1.15
                        }
                    }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        columnSpacing: 10
                        Repeater {
                            model: 4
                            AbstractButton {
                                id: lv
                                required property int index
                                readonly property bool on: App.animationLevel === index
                                readonly property bool fits: App.recommendedAnimationLevel === index
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.alignment: Qt.AlignTop
                                Layout.preferredWidth: 1
                                implicitHeight: Math.max(128, lvCol.implicitHeight + 28)
                                hoverEnabled: true
                                onClicked: Settings.animationLevel = index
                                // .mopt:hover: up 2 px in .25s cubic-bezier(.3,1.5,.5,1) (D-064)
                                transform: Translate {
                                    y: lv.hovered ? -2 : 0
                                    Behavior on y { enabled: Motion.level > 0; NumberAnimation { duration: 250; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 1.5, 0.5, 1, 1, 1] } }
                                }
                                scale: pressed ? 0.96 : 1
                                PressBehavior on scale {}
                                Accessible.role: Accessible.RadioButton
                                Accessible.checked: on
                                Accessible.name: page.levelNames[index]
                                background: Rectangle {
                                    radius: 14
                                    color: lv.on ? Qt.alpha(Theme.accent, Theme.dark ? 0.2 : 0.12) : Theme.surface2
                                    border.color: lv.on ? Theme.accent : lv.hovered ? Theme.border2 : Theme.border
                                    Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 200 } }
                                }
                                contentItem: ColumnLayout {
                                    id: lvCol
                                    spacing: 8
                                    RowLayout {
                                        Layout.leftMargin: 14; Layout.topMargin: 14
                                        spacing: 8
                                        Row {
                                            spacing: 3
                                            Layout.alignment: Qt.AlignVCenter
                                            Repeater {
                                                model: 4
                                                Rectangle {
                                                    required property int index
                                                    anchors.bottom: parent.bottom
                                                    width: 4; height: 5 + index * 3; radius: 2
                                                    color: index <= lv.index ? (lv.on ? Theme.accent : Theme.border2) : Theme.border
                                                }
                                            }
                                        }
                                        Text { text: page.levelNames[lv.index]; color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                                    }
                                    Text {
                                        Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14
                                        text: page.levelHints[lv.index]
                                        wrapMode: Text.Wrap
                                        color: Theme.muted; font.pixelSize: 12; lineHeight: 1.1
                                    }
                                    Item { Layout.fillHeight: true }
                                    Rectangle {
                                        visible: lv.fits
                                        Layout.leftMargin: 14; Layout.bottomMargin: 14
                                        radius: 10; implicitHeight: 20; implicitWidth: fitText.implicitWidth + 16
                                        color: Theme.tint
                                        Text { id: fitText; anchors.centerIn: parent; text: qsTr("Fits this PC"); color: Theme.accentText; font.pixelSize: 11; font.weight: Font.DemiBold }
                                    }
                                }
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: Math.max(48, infoRow.implicitHeight + 24)
                        radius: 12
                        color: Theme.surface2
                        RowLayout {
                            id: infoRow
                            anchors.fill: parent
                            anchors.leftMargin: 14; anchors.rightMargin: 14
                            spacing: 10
                            Icon { name: "cpu"; size: 18; color: Theme.accentText }   // Settings:153 (D-065, the icon)
                            Text {
                                Layout.fillWidth: true; wrapMode: Text.Wrap
                                // Settings:153, :514: the hardware it was chosen for (D-065)
                                readonly property string hw: {
                                    const parts = []
                                    if (App.cpuThreads > 0) parts.push(qsTr("%1 processor threads").arg(App.cpuThreads))
                                    if (App.memoryGiB > 0) parts.push(qsTr("%1 GB of memory").arg(Math.round(App.memoryGiB)))
                                    if (App.gpuName.length > 0) parts.push(qsTr("graphics card %1").arg(App.gpuName))
                                    return parts.join(", ")
                                }
                                text: (Settings.animationLevel < 0 ? qsTr("Chosen automatically: %1.") : qsTr("This computer suits: %1.")).arg(page.levelNames[App.recommendedAnimationLevel])
                                      + (hw ? " " + hw.charAt(0).toUpperCase() + hw.slice(1) + "." : "")
                                color: Theme.text2; font.pixelSize: 13
                            }
                            PrimaryButton {
                                visible: Settings.animationLevel >= 0
                                secondary: true
                                implicitHeight: 36
                                text: qsTr("Choose automatically")
                                onClicked: Settings.animationLevel = -1
                            }
                        }
                    }
                }

                // ================= Voice and microphone
                Card {
                    visible: page.section === "voice"
                    spacing: 18
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text { text: qsTr("Speech language"); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                        Chips {
                            model: [{ label: qsTr("Auto"), value: "auto" }, { label: "Русский", value: "ru" }, { label: "English", value: "en" },
                                    { label: "Türkçe", value: "tr" }, { label: "Oʻzbekcha", value: "uz" }]
                            value: Settings.speechLanguage
                            onPicked: (v) => Settings.speechLanguage = v
                        }
                        Rectangle {
                            visible: Settings.speechLanguage === "uz"
                            Layout.fillWidth: true
                            implicitHeight: uzRow.implicitHeight + 24
                            radius: 12
                            color: Theme.surface3
                            RowLayout {
                                id: uzRow
                                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                                spacing: 12
                                Text { text: qsTr("Write Uzbek in"); color: Theme.text; font.pixelSize: 14 }
                                Seg {
                                    tabHeight: 28; sidePad: 12; fontSize: 13
                                    squash: true
                                    model: [{ label: "Lotin", value: "latin" }, { label: "Кирилл", value: "cyrillic" }]
                                    value: Settings.uzScript
                                    onPicked: (v) => Settings.uzScript = v
                                }
                                Text { Layout.fillWidth: true; text: qsTr("Typed text is recognised by its keyboard layout"); color: Theme.muted; font.pixelSize: 12; elide: Text.ElideRight }
                            }
                        }
                    }
                    Line {
                        label: qsTr("Microphone")
                        Dropdown {
                            implicitWidth: 260
                            property var mics: App.microphones()
                            model: mics.map(m => ({ label: m.id === "" ? qsTr("System default microphone") : m.name, value: m.id }))
                            value: Settings.micId
                            onPicked: (v) => Settings.micId = v
                            onPressedChanged: if (pressed) mics = App.microphones()
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        ColumnLayout {
                            spacing: 2
                            Text { text: qsTr("Recognise in parts every"); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                            Text { text: qsTr("While you speak, finished parts already turn into text. The cut is made at a pause in speech."); color: Theme.muted; font.pixelSize: 13 }
                        }
                        Chips {
                            model: [{ label: qsTr("30 seconds"), value: 30 }, { label: qsTr("1 minute (recommended)"), value: 60 },
                                    { label: qsTr("2 minutes"), value: 120 }, { label: qsTr("5 minutes"), value: 300 }]
                            value: Settings.chunkSeconds
                            onPicked: (v) => Settings.chunkSeconds = v
                        }
                    }
                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
                    Line {
                        label: qsTr("Longest recording")
                        weight: Font.DemiBold
                        Text { text: qsTr("15 minutes. Files up to 1 hour are split into parts by themselves"); color: Theme.muted; font.pixelSize: 14 }
                    }
                }

                // ================= Hotkeys
                Card {
                    id: hkCard
                    visible: page.section === "hotkeys"
                    topPad: 14; bottomPad: 14
                    spacing: 4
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
                        Layout.topMargin: 12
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

                // ================= Screen edge (stage 5)
                Card {
                    visible: page.section === "edge"
                    EdgeSettings { Layout.fillWidth: true }
                }

                // ================= Copying and history
                Card {
                    visible: page.section === "history"
                    topPad: 18; bottomPad: 18
                    spacing: 4
                    Text { text: qsTr("Copy automatically"); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                    Text { Layout.bottomMargin: 6; text: qsTr("Text typed by hand is never copied or saved by itself."); color: Theme.muted; font.pixelSize: 13 }
                    CheckLine { label: qsTr("After voice recognition"); value: Settings.autoCopyVoice; onFlipped: (v) => Settings.autoCopyVoice = v }
                    CheckLine { label: qsTr("The result of paraphrase, translation or fix"); value: Settings.autoCopyResult; onFlipped: (v) => Settings.autoCopyResult = v }
                    CheckLine { label: qsTr("Show the notice «Copied»"); value: Settings.copyToast; onFlipped: (v) => Settings.copyToast = v }
                }
                Card {
                    visible: page.section === "history"
                    topPad: 18; bottomPad: 18
                    spacing: 4
                    Text { text: qsTr("Save to history"); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                    Text { Layout.fillWidth: true; Layout.bottomMargin: 6; wrapMode: Text.Wrap; text: qsTr("You can pick several. Paraphrase, translation and edits are saved as versions of the original record."); color: Theme.muted; font.pixelSize: 13 }
                    CheckLine { label: qsTr("After voice recognition"); value: Settings.saveAfterVoice; onFlipped: (v) => Settings.saveAfterVoice = v }
                    CheckLine { label: qsTr("After paraphrase, translation or fix"); value: Settings.saveAfterProcess; onFlipped: (v) => Settings.saveAfterProcess = v }
                    CheckLine { label: qsTr("After pressing «Copy»"); value: Settings.saveAfterCopy; onFlipped: (v) => Settings.saveAfterCopy = v }
                    Text { Layout.fillWidth: true; Layout.topMargin: 6; wrapMode: Text.Wrap; text: qsTr("The «Save» button always works. Up to 10 000 records are kept, the oldest go to the archive."); color: Theme.muted; font.pixelSize: 13 }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 10
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            Text { Layout.fillWidth: true; text: qsTr("In the history now"); color: Theme.text2; font.pixelSize: 13 }
                            Text { text: qsTr("%1 of 10 000").arg(History.activeCount.toLocaleString(Qt.locale(), "f", 0)); color: Theme.text; font.pixelSize: 13; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                        }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 6; radius: 3; color: Theme.border
                            Rectangle { width: Math.max(6, parent.width * History.activeCount / 10000); height: 6; radius: 3; color: Theme.accentText }
                        }
                    }
                }
                Card {
                    visible: page.section === "history"
                    topPad: 18; bottomPad: 18
                    Line {
                        label: qsTr("Delete from the archive after")
                        Dropdown {
                            implicitWidth: 140
                            model: [{ label: qsTr("7 days"), value: 7 }, { label: qsTr("14 days"), value: 14 }, { label: qsTr("30 days"), value: 30 },
                                    { label: qsTr("90 days"), value: 90 }, { label: qsTr("Never"), value: 0 }]
                            value: Settings.archiveDays
                            onPicked: (v) => Settings.archiveDays = v
                        }
                    }
                }

                // ================= OpenAI key
                Card {
                    visible: page.section === "key"
                    spacing: 14
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: qsTr("OpenAI key"); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: qsTr("Paste the key you were sent, or your own from platform.openai.com. It is kept in the system's protected store.")
                            color: Theme.muted; font.pixelSize: 13
                        }
                    }
                    KeyField { Layout.fillWidth: true; Layout.maximumWidth: 560; Layout.topMargin: 3 }
                    RowLayout {
                        spacing: 8
                        visible: statusText.text.length > 0
                        Icon {
                            visible: KeyCheck.state === KeyCheck.Valid || (Secrets.hasKey && KeyCheck.state === KeyCheck.Idle)
                            name: "check"; size: 15; color: Theme.accentText
                        }
                        Text {
                            id: statusText
                            color: KeyCheck.state === KeyCheck.Valid || KeyCheck.state === KeyCheck.Idle ? Theme.accentText
                                 : KeyCheck.state === KeyCheck.Checking ? Theme.muted
                                 : KeyCheck.state === KeyCheck.Offline ? Theme.warning : Theme.danger
                            font.pixelSize: 13
                            text: Secrets.error.length > 0 ? qsTr("Password store error: %1").arg(Secrets.error)
                                : KeyCheck.state === KeyCheck.Checking ? qsTr("Checking the key…")
                                : KeyCheck.state === KeyCheck.Valid ? qsTr("The key works, it ends with %1").arg(Secrets.lastFour)
                                : KeyCheck.state === KeyCheck.Invalid ? qsTr("OpenAI does not accept this key. Check that it was copied whole.")
                                : KeyCheck.state === KeyCheck.NoFunds ? qsTr("The key works, but the account has run out of money.")
                                : KeyCheck.state === KeyCheck.Offline ? qsTr("No connection to OpenAI. Check the internet and try again.")
                                : KeyCheck.state === KeyCheck.Failed ? qsTr("OpenAI answered with an error. Try again later.")
                                : Secrets.hasKey ? qsTr("A key is saved, it ends with %1").arg(Secrets.lastFour) : ""
                        }
                        Item { Layout.preferredWidth: 12 }
                        Text {
                            visible: Secrets.hasKey
                            text: "<a href='#'>" + qsTr("Check again") + "</a>"
                            linkColor: Theme.accentText; font.pixelSize: 13
                            onLinkActivated: KeyCheck.check(Secrets.key())
                        }
                        Text {
                            visible: Secrets.hasKey
                            text: "<a href='#'>" + qsTr("Remove") + "</a>"
                            linkColor: Theme.danger; font.pixelSize: 13
                            onLinkActivated: { Secrets.clear(); KeyCheck.reset() }
                        }
                    }
                }

                // ================= Usage
                Card {
                    visible: page.section === "usage"
                    UsageCard { Layout.fillWidth: true; visible: page.section === "usage" }
                }

                // ================= Backup
                Card {
                    visible: page.section === "backup"
                    spacing: 14
                    Text { text: qsTr("History backup"); color: Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
                    Text { text: qsTr("One JSON file with records, versions, tags, favourites and the archive."); color: Theme.muted; font.pixelSize: 13 }
                    PrimaryButton { implicitHeight: 44; text: qsTr("Save a copy…"); onClicked: exportDialog.open() }
                    // Drop zone for restoring (canvas data-ms-drop on the page colour, 240 px)
                    Rectangle {
                        id: restoreBox
                        Layout.fillWidth: true
                        implicitHeight: 240
                        radius: 16
                        color: Theme.bg
                        property string phase: "idle"
                        property string fileName: ""
                        DropArea {
                            id: drop
                            anchors.fill: parent
                            onDropped: (d) => { if (d.hasUrls) restoreBox.start(d.urls[0]) }
                        }
                        // the restore itself is quick: the "work" phase shows for a moment, as on the canvas
                        function start(url) {
                            fileName = decodeURIComponent(url.toString().split("/").pop())
                            phase = "work"
                            pending = url
                            workT.restart()
                        }
                        property url pending
                        Timer { id: workT; interval: 700; onTriggered: {
                            const err = History.restoreUrl(restoreBox.pending)
                            backupNote.bad = err.length > 0
                            backupNote.text = err
                            if (err) { restoreBox.phase = "idle"; return }
                            restoreBox.phase = "done"
                            doneT.restart()
                        } }
                        Timer { id: doneT; interval: 2600; onTriggered: restoreBox.phase = "idle" }
                        FileDrop {
                            anchors.fill: parent
                            surface: Theme.surface2
                            hot: drop.containsDrag
                            phase: restoreBox.phase
                            progress: restoreBox.phase === "work" ? 0.6 : 1
                            title: phase === "done" ? qsTr("History restored") : phase === "work" ? qsTr("Restoring") + " " + restoreBox.fileName : qsTr("Restore from a copy")
                            sub: phase === "done" ? restoreBox.fileName : phase === "work" ? qsTr("The current history is saved separately") : qsTr("Drop a .json file here")
                            onClicked: importDialog.open()
                        }
                    }
                    Text {
                        id: backupNote
                        Layout.fillWidth: true
                        visible: text.length > 0
                        wrapMode: Text.Wrap
                        font.pixelSize: 13
                        property bool bad: false
                        color: bad ? Theme.danger : Theme.accentText
                    }
                    // Glass file dialogs: an error keeps the dialog open (it shakes and says why).
                    GlassFileDialog {
                        id: exportDialog
                        mode: "save"
                        defaultName: "voicetotext-history-" + Qt.formatDate(new Date(), "yyyy-MM-dd") + ".json"
                        action: (url) => {
                            const err = History.exportUrl(url)
                            backupNote.bad = err.length > 0
                            backupNote.text = err || qsTr("Saved.")
                            return err
                        }
                    }
                    GlassFileDialog {
                        id: importDialog
                        mode: "open"
                        action: (url) => {
                            const err = History.restoreUrl(url)
                            backupNote.bad = err.length > 0
                            backupNote.text = err || qsTr("Restored. The previous history was saved as a file next to the program data.")
                            return err
                        }
                        // the drop zone shows the result once the dialog has closed
                        onAccepted: {
                            restoreBox.fileName = decodeURIComponent(selectedFile.toString().split("/").pop())
                            restoreBox.phase = "done"
                            doneT.restart()
                        }
                    }
                }

                // ================= About (canvas: version card, then the automatic check switch)
                Card {
                    visible: page.section === "about"
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 18
                        Image { source: "image://appicon/" + Settings.accent; sourceSize: Qt.size(112, 112); Layout.preferredWidth: 56; Layout.preferredHeight: 56 }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: "Voice to text " + App.version; color: Theme.text; font.pixelSize: 17; font.weight: Font.DemiBold }
                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                text: Updates.checking ? qsTr("Checking GitHub…")
                                    : Updates.error.length > 0 ? Updates.error
                                    : Updates.lastCheckText.length === 0 ? qsTr("Not checked yet.")
                                    : (Updates.lastCheckText + " " + (Updates.latest.length > 0 ? qsTr("Version %1 is available.").arg(Updates.latest) : qsTr("No new versions.")))
                                color: Updates.error.length > 0 && !Updates.checking ? Theme.warning : Theme.muted
                                font.pixelSize: 13
                            }
                        }
                        AbstractButton {
                            id: checkBtn
                            implicitHeight: 44
                            implicitWidth: checkRow.implicitWidth + 36
                            hoverEnabled: true
                            enabled: !Updates.checking
                            onClicked: Updates.latest.length > 0 ? page.openUpdates(false) : Updates.check()
                            scale: pressed ? 0.97 : 1
                            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                            background: Rectangle { radius: 12; color: checkBtn.hovered ? Theme.surface3 : "transparent"; border.color: Theme.border2 }
                            contentItem: Item {
                                RowLayout {
                                    id: checkRow
                                    anchors.centerIn: parent
                                    spacing: 8
                                    Icon {
                                        name: Updates.latest.length > 0 ? "download" : "refresh-cw"; size: 16; color: Theme.text
                                        RotationAnimation on rotation { running: Updates.checking; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                                        rotation: 0
                                    }
                                    Text { text: Updates.latest.length > 0 ? qsTr("What is new") : qsTr("Check now"); color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                                }
                            }
                        }
                    }
                }
                Card {
                    visible: page.section === "about"
                    topPad: 14; bottomPad: 14
                    spacing: 4
                    ToggleLine {
                        label: qsTr("Check for updates by itself")
                        hint: qsTr("At start and every 3 hours while the program runs")
                        checked: Settings.autoUpdate
                        divider: Updates.older.length > 0
                        onToggled: (v) => Settings.autoUpdate = v
                    }
                    Line {
                        visible: Updates.older.length > 0
                        Layout.topMargin: 6
                        label: qsTr("Return to an earlier version")
                        weight: Font.Medium
                        AbstractButton {
                            id: backBtn
                            implicitHeight: 36
                            implicitWidth: backText.implicitWidth + 28
                            hoverEnabled: true
                            onClicked: page.openUpdates(true)
                            background: Rectangle { radius: 10; color: backBtn.hovered ? Theme.surface3 : "transparent"; border.color: Theme.border2 }
                            contentItem: Text { id: backText; text: qsTr("Choose"); color: Theme.text; font.pixelSize: 13; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        }
                    }
                }
            }
        }
    }

    signal openUpdates(bool older)
    function restore(url) {
        const err = History.restoreUrl(url)
        backupNote.bad = err.length > 0
        backupNote.text = err || qsTr("Restored. The previous history was saved as a file next to the program data.")
    }

    // ---- building blocks
    component Card: Rectangle {
        default property alias rows: col.data
        property int topPad: 22
        property int bottomPad: 22
        property alias spacing: col.spacing
        Layout.fillWidth: true
        implicitHeight: col.implicitHeight + topPad + bottomPad
        radius: 16
        color: Theme.surface
        border.color: Theme.border
        ColumnLayout {
            id: col
            x: 22
            y: parent.topPad
            width: parent.width - 44
            spacing: 0
        }
    }
    // Title on the left, a control on the right.
    component Line: RowLayout {
        property string label
        property int weight: Font.DemiBold
        default property alias control: slot.data
        Layout.fillWidth: true
        spacing: 16
        Text { Layout.fillWidth: true; text: parent.label; color: Theme.text; font.pixelSize: 15; font.weight: parent.weight; wrapMode: Text.Wrap }
        Item { id: slot; implicitWidth: childrenRect.width; implicitHeight: childrenRect.height }
    }
    // A switch row, 56 px high with a divider (canvas "Поведение").
    component ToggleLine: Item {
        id: tl
        property string label
        property string hint
        property bool checked
        property bool divider: true
        signal toggled(bool v)
        Layout.fillWidth: true
        implicitHeight: Math.max(56, tlCol.implicitHeight + 18)
        ColumnLayout {
            id: tlCol
            anchors.left: parent.left; anchors.right: sw2.left; anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text { Layout.fillWidth: true; text: tl.label; color: Theme.text; font.pixelSize: 15; font.weight: Font.Medium; wrapMode: Text.Wrap }
            Text { Layout.fillWidth: true; visible: tl.hint.length > 0; text: tl.hint; color: Theme.muted; font.pixelSize: 13; wrapMode: Text.Wrap }
        }
        ToggleSwitch { id: sw2; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: tl.checked; onFlip: (v) => tl.toggled(v) }
        Rectangle { visible: tl.divider; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.border }
    }
    // A check box line, 40 px (canvas "Копирование и история").
    component CheckLine: AbstractButton {
        id: cl
        property string label
        property bool value
        signal flipped(bool v)
        Layout.fillWidth: true
        implicitHeight: 40
        onClicked: cl.flipped(!cl.value)
        Accessible.role: Accessible.CheckBox
        Accessible.checked: value
        Accessible.name: label
        contentItem: RowLayout {
            spacing: 12
            Tick { checked: cl.value; onClicked: cl.flipped(checked) }
            Text { Layout.fillWidth: true; text: cl.label; color: Theme.text; font.pixelSize: 14 }
        }
        background: null
    }
    // Choice chips: 36 px pills, the chosen one tinted with an accent outline (canvas).
    component Chips: Flow {
        id: ch
        property var model: []
        property var value
        signal picked(var v)
        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: ch.model
            AbstractButton {
                id: chip
                required property var modelData
                readonly property bool on: ch.value === modelData.value
                implicitHeight: 36
                implicitWidth: chipText.implicitWidth + 28
                hoverEnabled: true
                onClicked: ch.picked(modelData.value)
                Accessible.role: Accessible.RadioButton
                Accessible.checked: on
                Accessible.name: modelData.label
                scale: pressed ? 0.97 : 1
                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                background: Rectangle {
                    radius: 18
                    color: chip.on ? Theme.tint : chip.hovered ? Qt.alpha(Theme.tint, 0.4) : "transparent"
                    border.color: chip.on ? Theme.accentText : Theme.border
                    Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 200 } }
                    Behavior on border.color { enabled: !Theme.changing; ColorAnimation { duration: 200 } }
                }
                contentItem: Text {
                    id: chipText
                    text: chip.modelData.label
                    color: chip.on ? Theme.accentText : chip.hovered ? Theme.text : Theme.muted
                    font.pixelSize: 13; font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}
