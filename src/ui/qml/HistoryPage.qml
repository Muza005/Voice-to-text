import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// History (SPEC 6, canvas History board): sidebar with tabs and filters, search with Ctrl+F,
// period, cards with versions, archive with hold-to-confirm, selection of several, detail view.
Item {
    id: hp
    signal back()
    signal openInEditor(var record, var version)

    property string view: "list"          // list | detail
    property var detail: ({})
    property var detailVersion: null      // a version map, or null for the record itself
    property bool selecting: false
    property var picked: ({})             // "r12" / "v34" -> { record: id } / { version: id }
    property int pickedCount: 0
    property bool sideOpen: true
    property var expanded: ({})           // record id -> true
    property var counts: History.typeCounts()

    readonly property var kinds: ({
        voice: { label: qsTr("Voice", "history kind"), icon: "audio-lines", bg: Theme.dark ? "#2a2f38" : "#ebe8e1", fg: Theme.dark ? "#c9ced6" : "#3f4148" },
        text: { label: qsTr("Text", "history kind"), icon: "file-text", bg: Theme.dark ? "#2a2f38" : "#ebe8e1", fg: Theme.dark ? "#c9ced6" : "#3f4148" },
        file: { label: qsTr("Audio file"), icon: "upload", bg: Theme.dark ? "#2a2f38" : "#ebe8e1", fg: Theme.dark ? "#c9ced6" : "#3f4148" },
        paraphrase: { label: qsTr("Paraphrase", "history kind"), bg: "#330f766e", fg: Theme.dark ? "#5edcc8" : "#0f766e" },
        translate: { label: qsTr("Translation", "history kind"), bg: "#33c2410c", fg: Theme.dark ? "#ff9e78" : "#c2410c" },
        fix: { label: qsTr("Fix", "history kind"), bg: "#339333ea", fg: Theme.dark ? "#d2a8ff" : "#7e22ce" },
        edit: { label: qsTr("Edit", "history kind"), bg: "#334f46e5", fg: Theme.dark ? "#a5a8ff" : "#4f46e5" }
    })
    readonly property var shortLang: ({ en: "EN", ru: "RU", tr: "TR", uz: "UZ" })

    function mmss(ms) { const s = Math.round(ms / 1000); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }
    function dayLabel(key) {
        if (key === "pinned") return qsTr("Pinned")
        const d = new Date(key + "T00:00:00")
        const t = new Date(); t.setHours(0, 0, 0, 0)
        const diff = Math.round((t - d) / 86400000)
        if (diff === 0) return qsTr("Today")
        if (diff === 1) return qsTr("Yesterday")
        return d.toLocaleDateString(Qt.locale(), d.getFullYear() === t.getFullYear() ? "d MMMM" : "d MMMM yyyy")
    }
    // Under a day header the time is enough; pinned records and the archive have no header.
    function timeLabel(dt, pinned) {
        const d = new Date(dt)
        const sameDay = d.toDateString() === new Date().toDateString()
        if (HistoryList.tab === "archive" && !sameDay) return d.toLocaleString(Qt.locale(), "d MMMM, HH:mm")
        return pinned && !sameDay ? d.toLocaleDateString(Qt.locale(), "d MMMM") : d.toLocaleTimeString(Qt.locale(), "HH:mm")
    }
    function note(v) {
        const p = v.params || {}
        if (v.kind === "translate") return (shortLang[p.sourceLanguage] || "…") + " → " + (shortLang[p.target] || "")
        if (v.kind === "paraphrase") return (p.auto ? qsTr("length auto") : qsTr("length %1%").arg(p.length || 100))
                                              + ", " + ({ light: qsTr("slightly"), notable: qsTr("noticeably"), retell: qsTr("retold") }[p.strength] || "")
        if (v.kind === "fix") return qsTr("spelling and punctuation")
        return qsTr("edited by hand")
    }
    function toggle(key, value) {
        const p = Object.assign({}, picked)
        if (p[key]) delete p[key]; else p[key] = value
        picked = p
        pickedCount = Object.keys(p).length
    }
    function endSelect() { selecting = false; picked = ({}); pickedCount = 0 }
    function openDetail(id, version) {
        detail = History.record(id)
        detailVersion = version || null
        view = "detail"
    }
    function refreshCounts() { counts = History.typeCounts() }
    function tagEditorFor(id, tags) { tagEditor.openFor(id, tags) }
    // Development screenshots only (VT_HISTORY): put the screen into a state.
    function devState(s) {
        const [what, arg] = s.split(":")
        if (what === "expand") { const e = {}; e[Number(arg)] = true; expanded = e }
        else if (what === "archive") HistoryList.tab = "archive"
        else if (what === "detail") openDetail(Number(arg), null)
        else if (what === "select") { selecting = true; toggle("r" + arg, { record: Number(arg) }) }
        else if (what === "tags") tagEditorFor(Number(arg), History.record(Number(arg)).tags)
        else if (what === "search") HistoryList.search = arg
    }
    Connections { target: History; function onChanged() { hp.refreshCounts(); if (hp.view === "detail" && hp.detail.id) hp.detail = History.record(hp.detail.id) } }

    Shortcut { sequence: "Ctrl+F"; enabled: hp.visible && hp.view === "list"; onActivated: searchField.forceActiveFocus() }
    Shortcut { sequence: "Escape"; enabled: hp.visible && (hp.view === "detail" || hp.selecting)
        onActivated: { if (hp.view === "detail") hp.view = "list"; else hp.endSelect() } }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ================= sidebar
        Rectangle {
            id: side
            Layout.fillHeight: true
            Layout.preferredWidth: hp.sideOpen ? 268 : 70
            Behavior on Layout.preferredWidth { NumberAnimation { duration: 450; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
            color: Theme.dark ? "#12141a" : "#efede8"
            clip: true
            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.border }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                anchors.topMargin: 14
                spacing: 4

                RowLayout {
                    Layout.preferredHeight: 48
                    Layout.bottomMargin: 10
                    spacing: 12
                    IconButton { iconName: "arrow-left"; tip: qsTr("Back to the editor"); implicitWidth: 34; implicitHeight: 34; Layout.leftMargin: 6; onClicked: hp.back() }
                    Text { text: qsTr("History"); color: Theme.text; font.pixelSize: 18; font.weight: Font.DemiBold; opacity: hp.sideOpen ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 200 } } }
                }

                Repeater {
                    model: [
                        { id: "all", label: qsTr("Records"), icon: "file-text", count: History.activeCount },
                        { id: "fav", label: qsTr("Favourites"), icon: "heart", count: History.favoriteCount },
                        { id: "archive", label: qsTr("Archive"), icon: "archive", count: History.archiveCount }
                    ]
                    AbstractButton {
                        id: tabBtn
                        required property var modelData
                        readonly property bool on: HistoryList.tab === modelData.id
                        Layout.fillWidth: true
                        implicitHeight: 42
                        hoverEnabled: true
                        onClicked: { HistoryList.tab = modelData.id; hp.view = "list"; hp.endSelect() }
                        ToolTip.visible: hovered && !hp.sideOpen; ToolTip.text: modelData.label
                        background: Rectangle { radius: 11; color: tabBtn.on ? (Theme.dark ? "#1f232b" : "#e4e1da") : tabBtn.hovered ? Theme.tint : "transparent" }
                        contentItem: RowLayout {
                            spacing: 12
                            Icon { Layout.leftMargin: 13; name: tabBtn.modelData.icon; size: 18; color: tabBtn.on ? Theme.text : Theme.muted }
                            Text { Layout.fillWidth: true; text: tabBtn.modelData.label; color: tabBtn.on ? Theme.text : Theme.muted; font.pixelSize: 14; font.weight: tabBtn.on ? Font.DemiBold : Font.Medium; opacity: hp.sideOpen ? 1 : 0 }
                            Text { Layout.rightMargin: 10; text: tabBtn.modelData.count; color: Theme.muted; font.pixelSize: 12; font.features: { "tnum": 1 }; opacity: hp.sideOpen ? 1 : 0 }
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; Layout.margins: 4; Layout.topMargin: 12; Layout.bottomMargin: 12; color: Theme.border }

                // filters
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: filters.implicitHeight
                    clip: true
                    visible: hp.sideOpen
                    opacity: hp.sideOpen ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    ScrollBar.vertical: ThinScrollBar {}
                    ColumnLayout {
                        id: filters
                        width: parent.width
                        spacing: 18
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: qsTr("TYPE"); color: Theme.muted; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.7; Layout.leftMargin: 6; Layout.bottomMargin: 4 }
                            Repeater {
                                model: [
                                    { id: "all", label: qsTr("All") }, { id: "voice", label: qsTr("Voice", "history kind") },
                                    { id: "paraphrase", label: qsTr("Paraphrase", "history kind") }, { id: "translate", label: qsTr("Translation", "history kind") },
                                    { id: "fix", label: qsTr("Fix", "history kind") }
                                ]
                                AbstractButton {
                                    id: typeBtn
                                    required property var modelData
                                    readonly property bool on: HistoryList.type === modelData.id
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    hoverEnabled: true
                                    onClicked: HistoryList.type = modelData.id
                                    background: Rectangle { radius: 9; color: typeBtn.on ? Theme.tint : typeBtn.hovered ? Qt.alpha(Theme.tint, 0.5) : "transparent" }
                                    contentItem: RowLayout {
                                        Text { Layout.leftMargin: 10; Layout.fillWidth: true; text: typeBtn.modelData.label; color: typeBtn.on ? Theme.accentText : Theme.text; font.pixelSize: 14; font.weight: Font.Medium }
                                        Text { Layout.rightMargin: 10; text: hp.counts[typeBtn.modelData.id] ?? ""; color: Theme.muted; font.pixelSize: 12 }
                                    }
                                }
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            RowLayout {
                                Layout.leftMargin: 6
                                Layout.rightMargin: 6
                                Text { Layout.fillWidth: true; text: qsTr("TAGS"); color: Theme.muted; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.7 }
                                Text { text: qsTr("%1 of %2").arg(History.tags.length).arg(20); color: Theme.muted; font.pixelSize: 11 }
                            }
                            Flow {
                                Layout.fillWidth: true
                                Layout.leftMargin: 6
                                spacing: 6
                                Repeater {
                                    model: History.tags
                                    TagFold {
                                        required property var modelData
                                        name: modelData.name
                                        colorName: modelData.color
                                        active: HistoryList.tagIds.indexOf(modelData.id) >= 0
                                        dim: HistoryList.tagIds.length > 0 && !active
                                        onClicked: {
                                            const l = HistoryList.tagIds.slice()
                                            const i = l.indexOf(modelData.id)
                                            if (i >= 0) l.splice(i, 1); else l.push(modelData.id)
                                            HistoryList.tagIds = l
                                        }
                                    }
                                }
                            }
                            AbstractButton {
                                id: newTagBtn
                                Layout.leftMargin: 6
                                implicitHeight: 28
                                implicitWidth: newTagRow.implicitWidth + 16
                                hoverEnabled: true
                                visible: History.tags.length < 20
                                onClicked: tagEditor.openFor(-1, [])
                                background: Rectangle { radius: 8; color: newTagBtn.hovered ? Theme.tint : "transparent"; border.color: Theme.border }
                                contentItem: RowLayout { id: newTagRow; spacing: 6
                                    Text { Layout.leftMargin: 8; text: "+"; color: Theme.muted; font.pixelSize: 14 }
                                    Text { Layout.rightMargin: 8; text: qsTr("New tag"); color: Theme.muted; font.pixelSize: 12 } }
                            }
                        }
                    }
                }
                Item { Layout.fillHeight: true; visible: !hp.sideOpen }
                AbstractButton {
                    id: collapse
                    Layout.fillWidth: true
                    implicitHeight: 42
                    hoverEnabled: true
                    onClicked: hp.sideOpen = !hp.sideOpen
                    Accessible.name: hp.sideOpen ? qsTr("Collapse the panel") : qsTr("Expand the panel")
                    background: Rectangle { radius: 11; color: collapse.hovered ? Theme.tint : "transparent" }
                    contentItem: RowLayout {
                        spacing: 12
                        Icon { Layout.leftMargin: 13; name: hp.sideOpen ? "panel-left-close" : "panel-left-open"; size: 18; color: Theme.muted }
                        Text { text: qsTr("Collapse the panel"); color: Theme.muted; font.pixelSize: 13; font.weight: Font.Medium; opacity: hp.sideOpen ? 1 : 0 }
                    }
                }
            }
        }

        // ================= list
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            visible: hp.view === "list"

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 76
                Layout.leftMargin: 28
                Layout.rightMargin: 28
                spacing: 12
                Text {
                    text: HistoryList.tab === "fav" ? qsTr("Favourites") : HistoryList.tab === "archive" ? qsTr("Archive") : qsTr("Records")
                    color: Theme.text; font.pixelSize: 22; font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredWidth: 340
                    Layout.preferredHeight: 44
                    radius: 12
                    color: Theme.surface
                    border.color: searchField.activeFocus ? Theme.accentText : Theme.border
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 10
                        spacing: 10
                        Icon { name: "search"; size: 17; color: Theme.muted }
                        TextField {
                            id: searchField
                            Layout.fillWidth: true
                            placeholderText: qsTr("Search in text and tags")
                            placeholderTextColor: Theme.muted
                            color: Theme.text
                            background: null
                            font.pixelSize: 14
                            leftPadding: 0
                            onTextChanged: searchDelay.restart()
                            Keys.onEscapePressed: text = ""
                        }
                        Timer { id: searchDelay; interval: 120; onTriggered: HistoryList.search = searchField.text }
                        Rectangle {
                            visible: searchField.text.length === 0
                            radius: 6; implicitHeight: 20; implicitWidth: kbdF.implicitWidth + 12
                            color: "transparent"; border.color: Theme.border
                            Text { id: kbdF; anchors.centerIn: parent; text: "Ctrl F"; color: Theme.muted; font.pixelSize: 11 }
                        }
                    }
                }
                AbstractButton {
                    id: periodBtn
                    readonly property bool has: HistoryList.from.getTime ? !isNaN(HistoryList.from.getTime()) : false
                    implicitHeight: 44
                    implicitWidth: periodRow.implicitWidth + 24
                    hoverEnabled: true
                    onClicked: period.open()
                    Accessible.name: qsTr("Period")
                    ToolTip.visible: hovered; ToolTip.delay: 600; ToolTip.text: qsTr("Period")
                    background: Rectangle { radius: 12; color: periodBtn.has ? Theme.tint : Theme.surface; border.color: periodBtn.has ? Theme.accentText : Theme.border }
                    contentItem: RowLayout {
                        id: periodRow
                        spacing: 8
                        Icon { Layout.leftMargin: 12; name: "calendar-days"; size: 18; color: periodBtn.has ? Theme.accentText : Theme.muted }
                        Text {
                            Layout.rightMargin: 12
                            visible: periodBtn.has
                            text: periodBtn.has ? HistoryList.from.toLocaleDateString(Qt.locale(), "d MMM") + " – " + HistoryList.to.toLocaleDateString(Qt.locale(), "d MMM") : ""
                            color: Theme.accentText; font.pixelSize: 14; font.weight: Font.DemiBold
                        }
                    }
                    DateRangePopup {
                        id: period
                        x: periodBtn.width - width
                        y: periodBtn.height + 8
                        onPicked: (f, t) => { HistoryList.from = f; HistoryList.to = t; close() }
                    }
                }
                IconButton {
                    visible: periodBtn.has
                    iconName: "x"; tip: qsTr("Clear the period")
                    onClicked: { HistoryList.from = new Date(NaN); HistoryList.to = new Date(NaN); period.hasFrom = false }
                }
                AbstractButton {
                    id: selectBtn
                    visible: HistoryList.tab !== "archive"
                    implicitHeight: 44
                    implicitWidth: selText.implicitWidth + 32
                    hoverEnabled: true
                    onClicked: hp.selecting ? hp.endSelect() : hp.selecting = true
                    background: Rectangle { radius: 12; color: hp.selecting ? Theme.tint : (selectBtn.hovered ? Theme.tint : "transparent"); border.color: hp.selecting ? Theme.accentText : Theme.border }
                    contentItem: Text { id: selText; text: hp.selecting ? qsTr("Cancel") : qsTr("Select"); color: hp.selecting ? Theme.accentText : Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

            // selection bar
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 28
                Layout.rightMargin: 28
                Layout.topMargin: 14
                Layout.preferredHeight: 60
                visible: hp.selecting
                radius: 14
                color: Theme.dark ? "#1b1d2e" : "#eceafd"
                border.color: Theme.accent
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 10
                    spacing: 12
                    Text { text: qsTr("Selected: %1").arg(hp.pickedCount); color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Text { Layout.fillWidth: true; text: qsTr("Whole records or single versions"); color: Theme.muted; font.pixelSize: 13; elide: Text.ElideRight }
                    HoldButton {
                        enabled: hp.pickedCount > 0
                        opacity: enabled ? 1 : 0.5
                        label: qsTr("To archive")
                        iconName: "archive"
                        tone: Theme.danger
                        borderColor: Qt.alpha(Theme.danger, 0.5)
                        onActivated: { History.archiveMany(Object.values(hp.picked)); hp.endSelect() }
                    }
                }
            }
            // archive note
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 28
                Layout.rightMargin: 28
                Layout.topMargin: 14
                Layout.preferredHeight: archNote.implicitHeight + 24
                visible: HistoryList.tab === "archive"
                radius: 12
                color: Theme.surface
                border.color: Theme.border
                Text {
                    id: archNote
                    anchors.fill: parent
                    anchors.margins: 12
                    anchors.leftMargin: 16
                    wrapMode: Text.Wrap
                    color: Theme.muted
                    font.pixelSize: 13
                    text: (Settings.archiveDays > 0 ? qsTr("Records are deleted by themselves after %n day(s), the term is set in Settings.", "", Settings.archiveDays)
                                                    : qsTr("The archive is never emptied by itself, this is set in Settings."))
                          + " " + qsTr("A grey record is the one a version was deleted from.")
                }
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: 8
                clip: true
                model: HistoryList
                spacing: 10
                leftMargin: 28
                rightMargin: 28
                topMargin: 8
                bottomMargin: 28
                reuseItems: true
                cacheBuffer: 600
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ThinScrollBar {}
                section.property: HistoryList.tab === "archive" ? "" : "day"
                section.delegate: Item {
                    required property string section
                    width: ListView.view.width - 56
                    height: 34
                    RowLayout {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        spacing: 6
                        Icon { visible: section === "pinned"; name: "bookmark"; size: 13; color: Theme.muted }
                        Text { text: hp.dayLabel(section).toUpperCase(); color: Theme.muted; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.7 }
                    }
                }
                delegate: HistoryCard {
                    width: ListView.view.width - 56
                    page: hp
                }

                // empty states
                Column {
                    anchors.centerIn: parent
                    spacing: 12
                    visible: list.count === 0
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: HistoryList.filtered ? qsTr("Nothing found") : HistoryList.tab === "archive" ? qsTr("The archive is empty")
                            : HistoryList.tab === "fav" ? qsTr("No favourites yet. Press the heart on a record.") : qsTr("No records yet. Dictate or process a text.")
                        color: Theme.text; font.pixelSize: 16; font.weight: Font.DemiBold
                    }
                    PrimaryButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: HistoryList.filtered
                        secondary: true
                        text: qsTr("Show all records")
                        onClicked: { searchField.text = ""; period.hasFrom = false; HistoryList.clearFilters() }
                    }
                }
            }
        }

        // ================= detail
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            visible: hp.view === "detail"
            readonly property var cur: hp.detailVersion || hp.detail

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 68
                Layout.leftMargin: 28
                Layout.rightMargin: 28
                spacing: 12
                AbstractButton {
                    id: backBtn
                    implicitHeight: 40
                    implicitWidth: backRow.implicitWidth + 24
                    hoverEnabled: true
                    onClicked: hp.view = "list"
                    background: Rectangle { radius: 11; color: backBtn.hovered ? Theme.tint : "transparent"; border.color: Theme.border }
                    contentItem: RowLayout { id: backRow; spacing: 8
                        Icon { Layout.leftMargin: 10; name: "arrow-left"; size: 16; color: Theme.text }
                        Text { Layout.rightMargin: 12; text: qsTr("Back"); color: Theme.text; font.pixelSize: 14; font.weight: Font.Medium } }
                }
                Text {
                    text: (hp.kinds[hp.detail.source] || hp.kinds.text).label + " " + qsTr("from %1").arg(hp.detail.created ? new Date(hp.detail.created).toLocaleDateString(Qt.locale(), "d MMMM") : "")
                    color: hp.detailVersion ? Theme.muted : Theme.text; font.pixelSize: 14
                }
                Icon { visible: !!hp.detailVersion; name: "arrow-left"; rotation: 180; size: 14; color: Theme.muted }
                Text { visible: !!hp.detailVersion; text: hp.detailVersion ? hp.kinds[hp.detailVersion.kind].label : ""; color: Theme.text; font.pixelSize: 14 }
                Item { Layout.fillWidth: true }
                CopyButton { textToCopy: parent.parent.cur ? parent.parent.cur.text || "" : "" }
                HoldButton {
                    visible: !hp.detail.archived && !(hp.detailVersion && hp.detailVersion.archived)
                    label: qsTr("To archive")
                    iconName: "archive"
                    tone: Theme.danger
                    borderColor: Qt.alpha(Theme.danger, 0.5)
                    onActivated: {
                        if (hp.detailVersion) { History.archiveVersion(hp.detailVersion.id); hp.detailVersion = null }
                        else { History.archiveRecord(hp.detail.id); hp.view = "list" }
                    }
                }
                PrimaryButton {
                    text: qsTr("Open in the editor")
                    onClicked: hp.openInEditor(hp.detail, hp.detailVersion)
                }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: article.implicitHeight + 70
                    clip: true
                    ScrollBar.vertical: ThinScrollBar {}
                    ColumnLayout {
                        id: article
                        x: 48
                        y: 30
                        width: Math.min(parent.width - 96, 760)
                        spacing: 16
                        RowLayout {
                            spacing: 10
                            Chip { kind: hp.detailVersion ? hp.detailVersion.kind : (hp.detail.source || "text") }
                            Text {
                                text: {
                                    const c = hp.detailVersion || hp.detail
                                    if (!c.created) return ""
                                    let s = new Date(c.created).toLocaleString(Qt.locale(), "d MMMM, HH:mm")
                                    if (!hp.detailVersion && hp.detail.durationMs > 0) s += ", " + hp.mmss(hp.detail.durationMs)
                                    if (hp.detailVersion) s += ", " + hp.note(hp.detailVersion)
                                    return s
                                }
                                color: Theme.muted; font.pixelSize: 13
                            }
                            Repeater {
                                model: hp.detail.tags || []
                                TagFold { required property var modelData; small: true; name: modelData.name; colorName: modelData.color }
                            }
                        }
                        TextEdit {
                            Layout.fillWidth: true
                            readOnly: true
                            selectByMouse: true
                            wrapMode: Text.Wrap
                            text: (hp.detailVersion || hp.detail).text || ""
                            color: Theme.text
                            selectionColor: Theme.tint
                            selectedTextColor: Theme.text
                            font.pixelSize: 18
                            font.letterSpacing: 0
                        }
                        Text {
                            readonly property string t: (hp.detailVersion || hp.detail).text || ""
                            text: qsTr("%1 characters, %2 words").arg(t.length).arg(t.split(/\s+/).filter(w => w).length)
                            color: Theme.muted; font.pixelSize: 13
                        }
                    }
                }
                Rectangle { Layout.fillHeight: true; Layout.preferredWidth: 1; color: Theme.border }
                Flickable {
                    Layout.preferredWidth: 290
                    Layout.fillHeight: true
                    contentHeight: vers.implicitHeight + 44
                    clip: true
                    ScrollBar.vertical: ThinScrollBar {}
                    ColumnLayout {
                        id: vers
                        x: 18; y: 22
                        width: 254
                        spacing: 8
                        Text { text: qsTr("SOURCE AND VERSIONS"); color: Theme.muted; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.7; Layout.leftMargin: 6; Layout.bottomMargin: 6 }
                        Repeater {
                            model: [null].concat(hp.detail.versions || [])
                            AbstractButton {
                                id: vb
                                required property var modelData
                                readonly property var v: modelData
                                readonly property bool cur: (v === null && !hp.detailVersion) || (v && hp.detailVersion && v.id === hp.detailVersion.id)
                                Layout.fillWidth: true
                                implicitHeight: vcol.implicitHeight + 24
                                hoverEnabled: true
                                onClicked: hp.detailVersion = v
                                background: Rectangle { radius: 12; color: vb.cur ? Theme.tint : vb.hovered ? Qt.alpha(Theme.tint, 0.5) : "transparent"; border.color: vb.cur ? Theme.accentText : Theme.border }
                                contentItem: ColumnLayout {
                                    id: vcol
                                    spacing: 6
                                    RowLayout {
                                        Layout.leftMargin: 12; Layout.topMargin: 12
                                        spacing: 8
                                        Chip { kind: vb.v ? vb.v.kind : (hp.detail.source || "text") }
                                        Text { text: vb.v ? new Date(vb.v.created).toLocaleTimeString(Qt.locale(), "HH:mm") : ""; color: Theme.muted; font.pixelSize: 12 }
                                    }
                                    Text {
                                        Layout.fillWidth: true; Layout.leftMargin: 12; Layout.rightMargin: 12; Layout.bottomMargin: 12
                                        text: (vb.v ? vb.v.text : hp.detail.text) || ""
                                        color: Theme.muted; font.pixelSize: 13
                                        wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    TagEditor { id: tagEditor }

    component Chip: Rectangle {
        property string kind
        readonly property var k: hp.kinds[kind] || hp.kinds.text
        radius: height / 2
        implicitHeight: 22
        implicitWidth: chipText.implicitWidth + 18
        color: k.bg
        Text { id: chipText; anchors.centerIn: parent; text: parent.k.label; color: parent.k.fg; font.pixelSize: 12; font.weight: Font.DemiBold }
    }
}
