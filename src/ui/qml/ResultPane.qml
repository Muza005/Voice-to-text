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
    signal copyRequested()
    function showSaved(message) { saved.text = message; saved.opacity = 1; savedTimer.restart() }

    readonly property bool busy: TextJob.busy
    readonly property string mode: busy || !result ? Settings.mode : (params.mode || Settings.mode)
    readonly property var langNames: ({ en: "English", ru: "Русский", tr: "Türkçe", uz: "Oʻzbekcha" })
    readonly property var shortNames: ({ en: "EN", ru: "RU", tr: "TR", uz: "UZ" })

    function verb() {
        return Settings.mode === "translate" ? qsTr("Translating") : Settings.mode === "fix" ? qsTr("Fixing") : qsTr("Paraphrasing")
    }
    function tag() {
        const p = params
        if (busy && TextJob.total > 1) return qsTr("part %1 of %2").arg(Math.min(TextJob.done + 1, TextJob.total)).arg(TextJob.total)
        if (!result || busy) return ""
        if (p.mode === "translate") return (shortNames[p.sourceLanguage] || "…") + " → " + shortNames[p.target]
        if (p.mode === "fix") return qsTr("Spelling and punctuation")
        const s = { light: qsTr("slightly"), notable: qsTr("noticeably"), retell: qsTr("retold") }[p.strength] || ""
        return (p.auto ? qsTr("Length auto") : qsTr("Length %1%").arg(p.length)) + ", " + s
    }

    radius: Theme.radius
    color: Theme.surface2
    border.color: out.activeFocus ? Theme.accentText : Theme.border
    Behavior on border.color { ColorAnimation { duration: 200 } }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- header
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: 48
            Layout.leftMargin: 18
            Layout.rightMargin: 12
            spacing: 10
            Text {
                text: pane.mode === "translate" ? qsTr("TRANSLATION") : pane.mode === "fix" ? qsTr("FIXED") : qsTr("PARAPHRASE")
                color: Theme.muted; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.7
            }
            Rectangle {
                visible: pane.tag().length > 0
                radius: height / 2
                implicitHeight: 24
                implicitWidth: tagText.implicitWidth + 20
                Layout.maximumWidth: implicitWidth
                Layout.fillWidth: true
                Layout.minimumWidth: 40
                color: Theme.tint
                clip: true
                Text { id: tagText; anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; verticalAlignment: Text.AlignVCenter
                       text: pane.tag(); color: Theme.accentText; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideRight }
            }
            Item { Layout.fillWidth: true }
            // Full names when there is room, short codes when the pane is narrow.
            Seg {
                visible: Settings.mode === "translate"
                tabHeight: 26
                readonly property bool compact: pane.width < (Settings.target === "uz" ? 700 : 560)
                model: compact ? [{ label: "EN", value: "en" }, { label: "RU", value: "ru" }, { label: "TR", value: "tr" }, { label: "UZ", value: "uz" }]
                               : [{ label: "English", value: "en" }, { label: "Русский", value: "ru" },
                                  { label: "Türkçe", value: "tr" }, { label: "Oʻzbekcha", value: "uz" }]
                value: Settings.target
                onPicked: (v) => { Settings.target = v; pane.manualTarget = v }
            }
            Seg {
                visible: Settings.mode === "translate" && Settings.target === "uz"
                tabHeight: 26
                model: pane.width < 620 ? [{ label: "Lat", value: "latin" }, { label: "Кир", value: "cyrillic" }]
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
            Layout.fillWidth: true
            Layout.fillHeight: true

            // waiting: three breathing dots and what is happening
            Column {
                anchors.centerIn: parent
                spacing: 16
                visible: pane.busy && TextJob.partial.length === 0
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    Repeater {
                        model: 3
                        Rectangle {
                            required property int index
                            width: 10; height: 10; radius: 5
                            color: "#f59e0b"
                            opacity: 0.3
                            SequentialAnimation on opacity {
                                running: pane.busy && Motion.level > 0
                                loops: Animation.Infinite
                                PauseAnimation { duration: index * 160 }
                                NumberAnimation { to: 1; duration: 380; easing.type: Easing.OutQuad }
                                NumberAnimation { to: 0.3; duration: 380; easing.type: Easing.InQuad }
                                PauseAnimation { duration: (2 - index) * 160 }
                            }
                        }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: pane.verb() + "…" + (TextJob.total > 1 ? "  " + qsTr("part %1 of %2").arg(Math.min(TextJob.done + 1, TextJob.total)).arg(TextJob.total) : "")
                    color: Theme.muted; font.pixelSize: 14
                }
            }

            // empty
            Column {
                anchors.centerIn: parent
                spacing: 12
                width: Math.min(parent.width - 48, 360)
                visible: !pane.busy && pane.result.length === 0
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
                ScrollBar.vertical: ThinScrollBar {}
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 10
                visible: pane.result.length > 0 || (pane.busy && TextJob.partial.length > 0)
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
                background: Rectangle { radius: 12; color: copyBtn.hovered ? Theme.tint : Theme.surface; border.color: Theme.border }
                contentItem: Item {
                    opacity: copyBtn.enabled ? 1 : 0.4
                    Icon { anchors.centerIn: parent; name: "copy"; size: 18; color: Theme.text; opacity: copyBtn.copied ? 0 : 1; scale: copyBtn.copied ? 0.6 : 1
                        Behavior on opacity { NumberAnimation { duration: 160 } } Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } } }
                    Icon { anchors.centerIn: parent; name: "check"; size: 18; color: Theme.accentText; opacity: copyBtn.copied ? 1 : 0; scale: copyBtn.copied ? 1 : 0.6
                        Behavior on opacity { NumberAnimation { duration: 160 } } Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } } }
                }
            }
            AbstractButton {
                id: saveBtn
                implicitHeight: 44
                implicitWidth: saveRow.implicitWidth + 28
                hoverEnabled: true
                enabled: pane.result.length > 0 && !pane.busy
                Accessible.name: qsTr("Save to history")
                onClicked: pane.saveRequested()
                background: Rectangle {
                    radius: 12
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: saveBtn.hovered ? Theme.accent : Theme.surface }
                        GradientStop { position: 1; color: saveBtn.hovered ? Theme.accentText : Theme.surface }
                    }
                    border.color: saveBtn.hovered ? "transparent" : Theme.border
                }
                contentItem: RowLayout {
                    id: saveRow
                    spacing: 8
                    opacity: saveBtn.enabled ? 1 : 0.4
                    Icon { name: "bookmark"; size: 15; color: saveBtn.hovered ? "white" : Theme.text }
                    Text { text: qsTr("Save"); color: saveBtn.hovered ? "white" : Theme.text; font.pixelSize: 14; font.weight: Font.Medium }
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
