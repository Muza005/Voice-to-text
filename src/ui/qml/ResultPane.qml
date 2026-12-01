import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// Right pane: the result, editable in place (Ctrl+Z, Ctrl+Shift+Z), with copy, save and reset.
// While OpenAI works it shows progress; long texts appear part by part.
// The dot sphere from the design replaces the waiting dots in stage 6.
Rectangle {
    id: pane
    property string result: ""
    property var params: ({})
    property string sourceLanguage: ""
    property string sourceText: ""
    property string sourceKind: "text"
    property string generated: ""   // what OpenAI returned, to tell a manual edit from it
    signal openSettings(string section)
    signal resetAll()
    signal saveRequested()
    signal runRequested()
    property alias sphere: sphere
    property bool sphereHidden: false
    signal copyRequested()
    function showSaved(message) { saved.text = message; saved.opacity = 1; savedTimer.restart() }

    readonly property bool busy: TextJob.busy
    readonly property string mode: Settings.mode
    readonly property var langNames: ({ en: "English", ru: "Русский", tr: "Türkçe", uz: "Oʻzbekcha" })
    readonly property var shortNames: ({ en: "EN", ru: "RU", tr: "TR", uz: "UZ" })

    function verb() {
        return Settings.mode === "translate" ? qsTr("Translating") : Settings.mode === "fix" ? qsTr("Fixing") : qsTr("Paraphrasing")
    }
    // The tag after the title (canvas): the current paraphrase settings, the number of fixes once
    // there is a result, the part counter while a long text runs. Translation shows the targets instead.
    function fixCount() {
        if (!result || params.mode !== "fix") return 0
        const a = sourceText.split(/\s+/), b = result.split(/\s+/)
        let n = 0
        for (let i = 0; i < Math.max(a.length, b.length); ++i) if (a[i] !== b[i]) ++n
        return n
    }
    function tag() {
        if (busy && TextJob.total > 1) return qsTr("part %1 of %2").arg(Math.min(TextJob.done + 1, TextJob.total)).arg(TextJob.total)
        if (Settings.mode === "fix") return result && params.mode === "fix" ? qsTr("Fixes made: %1").arg(fixCount()) : qsTr("Spelling and punctuation")
        if (Settings.mode !== "paraphrase") return ""
        const s = { light: qsTr("slightly"), notable: qsTr("noticeably"), retell: qsTr("retold") }[Settings.paraStrength] || ""
        return (Settings.paraAuto ? qsTr("Length auto") : qsTr("Length %1%").arg(Settings.paraLength)) + ", " + s
    }
    property string shownTag: tag()
    onShownTagChanged: if (shownTag) lastTag = shownTag
    property string lastTag: shownTag

    radius: 18
    color: Theme.surface2
    border.color: out.activeFocus ? Theme.accentText : Theme.border
    Behavior on border.color { enabled: !Theme.changing; ColorAnimation { duration: 200 } }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- header
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: 44
            Layout.topMargin: 12
            Layout.leftMargin: 18
            Layout.rightMargin: 14
            spacing: 10
            Text {
                text: pane.mode === "translate" ? qsTr("TRANSLATION") : pane.mode === "fix" ? qsTr("FIXED") : qsTr("PARAPHRASE")
                color: Theme.muted; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.7
            }
            Rectangle {
                // Keeps the last text while it fades, so the pill does not collapse mid-fade.
                readonly property bool on: pane.shownTag.length > 0
                opacity: on ? 1 : 0
                visible: opacity > 0.01
                transform: Translate { y: parent.on ? 0 : 4 }
                Behavior on opacity { NumberAnimation { duration: 300 } }
                radius: height / 2
                implicitHeight: 24
                implicitWidth: tagText.implicitWidth + 20
                // Full width; shrinks (with an ellipsis) only when the header has no room left.
                // Going away it also gives its place back, so the language tabs never get pushed out.
                property real w: on ? implicitWidth : 0
                Behavior on w { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                Layout.preferredWidth: w
                Layout.minimumWidth: Math.min(40, w)
                color: Theme.tint
                clip: true
                Text { id: tagText; anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; verticalAlignment: Text.AlignVCenter
                       text: pane.lastTag; color: Theme.accentText; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideRight }
            }
            Item { Layout.fillWidth: true }
            // Full names (canvas); short codes only when the window is very narrow.
            Seg {
                visible: opacity > 0.01
                opacity: Settings.mode === "translate" ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 350 } }
                transform: Translate { y: Settings.mode === "translate" ? 0 : 8; Behavior on y { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } } }
                tabHeight: 26
                readonly property bool compact: pane.width < (Settings.target === "uz" ? 640 : 460)
                model: compact ? [{ label: "EN", value: "en" }, { label: "RU", value: "ru" }, { label: "TR", value: "tr" }, { label: "UZ", value: "uz" }]
                               : [{ label: "English", value: "en" }, { label: "Русский", value: "ru" },
                                  { label: "Türkçe", value: "tr" }, { label: "Oʻzbekcha", value: "uz" }]
                value: Settings.target
                onPicked: (v) => { Settings.target = v; pane.manualTarget = v }
            }
            Seg {
                visible: opacity > 0.01
                opacity: Settings.mode === "translate" && Settings.target === "uz" ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 300 } }
                squash: true
                tabHeight: 26
                sidePad: 10
                model: pane.width < 640 ? [{ label: "Lat", value: "latin" }, { label: "Кир", value: "cyrillic" }]
                                        : [{ label: "Lotin", value: "latin" }, { label: "Кирилл", value: "cyrillic" }]
                value: Settings.targetScript
                onPicked: (v) => Settings.targetScript = v
            }
        }
        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            visible: pane.switchNote.length > 0 && Settings.mode === "translate"
            text: pane.switchNote
            color: Theme.muted; font.pixelSize: 12
            wrapMode: Text.Wrap
        }

        // ---- body
        Item {
            id: body
            Layout.fillWidth: true
            Layout.fillHeight: true

            // the thinking sphere of the canvas: idle in the accent colour while there is no result,
            // amber while the request runs, scattering (burst) when the answer comes, then gone
            property bool bursting: false
            property bool waited: false       // a request ran: its result comes with the burst
            Connections {
                target: TextJob
                function onBusyChanged() { if (TextJob.busy) body.waited = true }
            }
            Connections {
                target: pane
                function onResultChanged() {
                    if (body.waited && pane.result.length > 0) {
                        body.waited = false
                        if (Motion.level >= 2) { body.bursting = true; burstT.restart() }
                    }
                }
            }
            Timer { id: burstT; interval: 750; onTriggered: body.bursting = false }
            Sphere {
                id: sphere
                anchors.fill: parent
                readonly property bool wanted: ((pane.result.length === 0 && !(pane.busy && TextJob.partial.length > 0 && !body.waited)) || body.bursting || (pane.busy && body.waited))
                // hidden while the launch screen's sphere flies in and lands here (one sphere, D-036)
                visible: opacity > 0.01 && !pane.sphereHidden
                opacity: wanted ? 1 : 0
                // only the shown sphere takes the pointer (hover, drag, tap to run)
                interactive: wanted
                Behavior on opacity { NumberAnimation { duration: 300 } }
                phase: body.bursting ? "burst" : pane.busy ? "thinking" : "idle"
                color: pane.busy || body.bursting ? "#fbbf24" : Theme.accentText
                Behavior on color { ColorAnimation { duration: 500 } }
                Accessible.role: Accessible.Button
                Accessible.name: pane.busy ? pane.verb() + qsTr(", please wait") : qsTr("Waiting animation. Press to run")
                onTapped: pane.runRequested()
            }

            // no key yet: a line and the button under the sphere
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 20
                spacing: 12
                width: Math.min(parent.width - 48, 360)
                visible: !pane.busy && pane.result.length === 0 && !Secrets.hasKey
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    color: Theme.muted
                    font.pixelSize: 14
                    text: Secrets.hasKey ? qsTr("The result will appear here.") : qsTr("Add your OpenAI key to start.")
                }
                PrimaryButton {
                    visible: Secrets.loaded && !Secrets.hasKey
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Open settings")
                    onClicked: pane.openSettings("key")
                }
            }

            // result, editable
            ScrollView {
                id: outView
                ScrollBar.vertical: ThinScrollBar {}
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 10
                visible: (pane.result.length > 0 && !body.bursting) || (pane.busy && TextJob.partial.length > 0 && !body.waited)
                opacity: visible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 300 } }
                TextArea {
                    id: out
                    objectName: "resultText"
                    text: pane.busy ? TextJob.partial : pane.result
                    readOnly: pane.busy
                    color: Theme.text
                    selectionColor: Theme.tint
                    selectedTextColor: Theme.text
                    wrapMode: TextArea.Wrap
                    font.pixelSize: Settings.fontPx
                    background: null
                    padding: 0
                    rightPadding: 14
                    topPadding: 8
                    bottomPadding: 10
                    Accessible.name: qsTr("Result, can be edited. Ctrl+Z undoes, Ctrl+Shift+Z redoes")
                    onTextChanged: if (!pane.busy && text !== pane.result) pane.result = text
                }
            }
        }

        // ---- footer
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: 88
            Layout.leftMargin: 14
            Layout.rightMargin: 14
            spacing: 8

            AbstractButton {
                id: copyBtn
                property bool copied: false
                implicitWidth: 44; implicitHeight: 44
                hoverEnabled: true
                enabled: pane.result.length > 0 && !pane.busy
                Accessible.name: copied ? qsTr("Copied") : qsTr("Copy the result")
                ToolTip.visible: hovered; ToolTip.delay: 500; ToolTip.text: qsTr("Copy (Ctrl+Shift+C)")
                onClicked: { pane.copyRequested(); copied = true; copiedTimer.restart() }
                Timer { id: copiedTimer; interval: 2000; onTriggered: copyBtn.copied = false }
                background: Rectangle { radius: 12; color: copyBtn.hovered ? Theme.surface3 : Theme.surface; border.color: Theme.border }
                contentItem: Item {
                    opacity: copyBtn.enabled ? 1 : 0.4
                    CopyGlyph { anchors.centerIn: parent; size: 19; on: copyBtn.copied; color: Theme.text }
                }
            }
            // Canvas .savebtn: 136×44; a 32 px gradient square with the bookmark and the label;
            // on hover the square grows over the whole button and the label slides away.
            AbstractButton {
                id: saveBtn
                implicitWidth: 136
                implicitHeight: 44
                hoverEnabled: true
                enabled: (pane.result.length > 0 || pane.sourceText.length > 0) && !pane.busy
                opacity: enabled ? 1 : 0.45
                Accessible.name: qsTr("Save to history")
                onClicked: pane.saveRequested()
                scale: pressed ? 0.95 : 1
                Behavior on scale { NumberAnimation { duration: 300 } }
                readonly property bool open: hovered || visualFocus
                background: Rectangle { radius: 12; color: Theme.surface; border.color: Theme.border }
                contentItem: Item {
                    clip: true
                    Rectangle {
                        id: sq
                        x: 6; y: (parent.height - 32) / 2   // 1 px border + 5 px padding, centred when open
                        width: saveBtn.open ? 124 : 32
                        height: 32
                        radius: 9
                        Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                        gradient: Gradient {
                            GradientStop { position: 0; color: Theme.accentText }
                            GradientStop { position: 1; color: Theme.accent }
                        }
                        Icon { anchors.centerIn: parent; name: "bookmark"; filled: true; size: 14; color: "white" }
                    }
                    Text {
                        x: 38
                        width: 92
                        height: parent.height
                        text: qsTr("Save")
                        color: Theme.text
                        font.pixelSize: 14; font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        opacity: saveBtn.open ? 0 : 1
                        transform: Translate { x: saveBtn.open ? 10 : 0; Behavior on x { NumberAnimation { duration: 300 } } }
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                    }
                }
            }
            Text {
                id: saved
                opacity: 0
                color: Theme.accentText
                font.pixelSize: 13
                Behavior on opacity { NumberAnimation { duration: 250 } }
                Timer { id: savedTimer; interval: 2200; onTriggered: saved.opacity = 0 }
            }
            Item { Layout.fillWidth: true }
            AbstractButton {
                id: resetBtn
                implicitHeight: 44
                implicitWidth: resetText.implicitWidth + 28
                hoverEnabled: true
                onClicked: pane.resetAll()
                background: Rectangle { radius: 12; color: resetBtn.hovered ? Theme.tint : "transparent" }
                contentItem: Text { id: resetText; text: qsTr("Reset"); color: resetBtn.hovered ? Theme.text : Theme.muted; font.pixelSize: 14; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
        }
    }

    // Automatic target switch (SPEC 4): when the text is already in the target language, translate
    // to Russian (or to English from Russian), unless the user picked this target by hand for it.
    property string manualTarget: ""
    property string switchNote: ""
    // manualTarget: the target the user picked by hand, so the automatic switch does not undo it.
    function effectiveTarget(detected) {
        if (!detected || Settings.target !== detected || manualTarget === Settings.target) {
            switchNote = ""
            return Settings.target
        }
        const t = detected === "ru" ? "en" : "ru"
        switchNote = qsTr("The text is already in %1, so %2 is chosen. You can pick any.").arg(langNames[detected]).arg(langNames[t])
        Settings.target = t
        return t
    }

    Shortcut { sequence: "Ctrl+Shift+C"; enabled: pane.result.length > 0; onActivated: copyBtn.clicked() }
}
