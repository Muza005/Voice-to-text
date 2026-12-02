import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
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
    // the names of the chosen tags, for the title (B-009)
    readonly property string tagTitle: History.tags.filter(t => HistoryList.tagIds.indexOf(t.id) >= 0).map(t => "#" + t.name).join(", ")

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
    signal vanishIds(var ids)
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

        // ================= sidebar (shared with Settings), filters below the tabs
        SideNav {
            Layout.fillHeight: true
            openWidth: 268
            bottomPad: 16
            filtersButton: true
            filtersOn: HistoryList.filtered
            open: hp.sideOpen
            onOpenChanged: hp.sideOpen = open
            title: qsTr("History")
            items: [
                { id: "all", label: qsTr("Records"), icon: "file-text", count: History.activeCount },
                { id: "fav", label: qsTr("Favourites"), icon: "heart", count: History.favoriteCount },
                { id: "archive", label: qsTr("Archive"), icon: "archive", count: History.archiveCount }
            ]
            current: HistoryList.tab
            onPicked: (id) => { HistoryList.tab = id; hp.view = "list"; hp.endSelect() }
            onBack: hp.back()

            Flickable {
                anchors.fill: parent
                contentHeight: filters.implicitHeight + 16
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ThinScrollBar {}
                ColumnLayout {
                    id: filters
                    width: parent.width
                    spacing: 18
                    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; Layout.leftMargin: 4; Layout.rightMargin: 4; Layout.topMargin: 8; Layout.bottomMargin: -6; color: Theme.border }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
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
                                background: Rectangle { radius: 9; color: typeBtn.on ? Theme.surface3 : typeBtn.hovered ? Qt.alpha(Theme.surface3, 0.6) : "transparent" }
                                contentItem: RowLayout {
                                    Text { Layout.leftMargin: 10; Layout.fillWidth: true; text: typeBtn.modelData.label; color: typeBtn.on ? Theme.text : Theme.text2; font.pixelSize: 14; font.weight: Font.Medium }
                                    // with a tag chosen the totals do not apply: the chosen type shows what the list has (B-009)
                                    Text { Layout.rightMargin: 10; text: HistoryList.tagIds.length > 0 ? (typeBtn.on ? HistoryList.count : "") : (hp.counts[typeBtn.modelData.id] ?? ""); color: Theme.muted; font.pixelSize: 12 }
                                }
                            }
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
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
                        TagFold {
                            Layout.leftMargin: 6
                            visible: History.tags.length < 20
                            ghost: true
                            name: "+  " + qsTr("New tag")
                            onClicked: tagEditor.openFor(-1, [])
                        }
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
                    text: HistoryList.tab === "fav" ? qsTr("Favourites") : HistoryList.tab === "archive" ? qsTr("Archive") : hp.tagTitle.length > 0 ? hp.tagTitle : qsTr("All records")
                    color: Theme.text; font.pixelSize: 22; font.weight: 650
                    Layout.maximumWidth: 420; elide: Text.ElideRight
                    // History:121 h1.fadeup: comes in again on every tab (D-048)
                    property real fu: 1
                    NumberAnimation on fu { id: h1Fade; running: false; from: 0; to: 1; duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.25, 0.1, 0.25, 1, 1, 1] }
                    onTextChanged: if (Motion.level > 0) h1Fade.restart()
                    opacity: fu
                    id: h1
                    transform: Translate { y: (1 - h1.fu) * 6 }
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
                    onClicked: period.toggleOpen()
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
                        fromDate: HistoryList.from
                        untilDate: HistoryList.to
                        // canvas: the popover stays open with the chosen period until a click outside
                        onPicked: (f, t) => { HistoryList.from = f; HistoryList.to = t }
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
                    scale: pressed ? 0.97 : 1
                    PressBehavior on scale {}
                    // History:446: pressed is neutral — #2a2f38, border #3a404b, text #eceef2 (D-047)
                    background: Rectangle { radius: 12; color: hp.selecting ? Theme.border : (selectBtn.hovered ? Theme.surface3 : "transparent"); border.color: hp.selecting ? Theme.border2 : Theme.border }
                    contentItem: Text { id: selText; text: hp.selecting ? qsTr("Cancel") : qsTr("Select"); color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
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
                // History:139-146: .fadeup 8 px .35s (D-046)
                visible: hp.selecting
                property real fu: 1
                NumberAnimation on fu { id: selFade; running: false; from: 0; to: 1; duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.25, 0.1, 0.25, 1, 1, 1] }
                onVisibleChanged: if (visible && Motion.level > 0) selFade.restart()
                opacity: fu
                id: selBar
                transform: Translate { y: (1 - selBar.fu) * 8 }
                radius: 14
                color: Theme.dark ? "#1b1d2e" : "#eceafd"
                border.color: Theme.accent
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 10
                    spacing: 12
                    Text { text: qsTr("Selected: %1").arg(hp.pickedCount); color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Text { Layout.fillWidth: true; text: qsTr("Whole records or single versions"); color: Theme.text2; font.pixelSize: 13; elide: Text.ElideRight }
                    HoldButton {
                        enabled: hp.pickedCount > 0
                        opacity: enabled ? 1 : 0.5
                        label: qsTr("To archive")
                        holdHint: qsTr("Hold to move to the archive")
                        iconName: "archive"
                        tone: Theme.dark ? "#ffd5d5" : "#991b1b"
                        bg: Theme.dark ? "#3a1d22" : "#fde8e8"
                        borderColor: Theme.dark ? "#7f2a2a" : "#f3b4b4"
                        fillColor: "#dc2626"
                        onActivated: {
                            // the picked cards blow away first (canvas vanish), then they move
                            const picked = Object.values(hp.picked)
                            hp.vanishIds(picked.filter(p => p.record !== undefined).map(p => p.record))
                            hp.endSelect()
                            bulkLater.picked = picked
                            bulkLater.restart()
                        }
                        Timer { id: bulkLater; property var picked: []; interval: 1280; onTriggered: History.archiveMany(picked) }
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
                        Icon { visible: section === "pinned"; name: "pin"; size: 13; color: Theme.muted }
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
                        // History:178-182: only a period chosen — "no records for this period" (D-054)
                        text: HistoryList.filtered && !HistoryList.search && periodBtn.has ? qsTr("No records for this period")
                            : HistoryList.filtered ? qsTr("Nothing found") : HistoryList.tab === "archive" ? qsTr("The archive is empty")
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
            id: detailCol
            visible: hp.view === "detail"
            readonly property var cur: hp.detailVersion || hp.detail
            // History:255, :266 .fadeup: 0.35 s ease, 6 px, blur 4 px (D-053)
            property real fu: 1
            onVisibleChanged: if (visible && Motion.level > 0) { fu = 0; fuA.restart() }
            NumberAnimation on fu { id: fuA; running: false; to: 1; duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.25, 0.1, 0.25, 1, 1, 1] }
            opacity: fu
            transform: Translate { y: (1 - detailCol.fu) * 6 }
            layer.enabled: fu < 1 && Motion.level >= 2
            layer.effect: MultiEffect { blurEnabled: true; blurMax: 8; blur: (1 - detailCol.fu) * 0.5 }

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
                        Text { Layout.rightMargin: 12; text: qsTr("All records"); color: Theme.text; font.pixelSize: 14; font.weight: Font.Medium } }
                }
                Text {
                    text: (hp.kinds[hp.detail.source] || hp.kinds.text).label + " " + qsTr("from %1").arg(hp.detail.created ? new Date(hp.detail.created).toLocaleDateString(Qt.locale(), "d MMMM") : "")
                    color: hp.detailVersion ? Theme.muted : Theme.text; font.pixelSize: 14
                }
                Icon { visible: !!hp.detailVersion; name: "chevron-right"; size: 14; color: Theme.muted }   // History:256-259 (D-050)
                Text { visible: !!hp.detailVersion; text: hp.detailVersion ? hp.kinds[hp.detailVersion.kind].label : ""; color: Theme.text; font.pixelSize: 14 }
                Item { Layout.fillWidth: true }
                CopyButton { textToCopy: parent.parent.cur ? parent.parent.cur.text || "" : "" }
                HoldButton {
                    visible: !hp.detail.archived && !(hp.detailVersion && hp.detailVersion.archived)
                    label: qsTr("To archive")
                    holdHint: qsTr("Hold to move to the archive")
                    iconName: "archive"
                    tone: Theme.dark ? "#ffd5d5" : "#991b1b"
                    bg: Theme.dark ? "#3a1d22" : "#fde8e8"
                    borderColor: Theme.dark ? "#7f2a2a" : "#f3b4b4"
                    fillColor: "#dc2626"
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
                        // History:272: max-width 72ch at 18 px (D-049)
                        width: Math.min(parent.width - 96, 660)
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
                            id: reader
                            Layout.fillWidth: true
                            readOnly: true
                            LineHeight { document: reader.textDocument; percent: 175 }   // line-height 1.75 (D-049)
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
                                // History:278-280, :436: the others on the surface, text #c9ced6, line-height 1.45 (D-052)
                                background: Rectangle { radius: 12; color: vb.cur ? Theme.tint : Theme.surface; border.color: vb.cur ? Theme.accentText : vb.hovered ? Theme.border2 : Theme.border }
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
                                        color: Theme.text2; font.pixelSize: 13; lineHeight: 1.45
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
