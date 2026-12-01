import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import VoiceToText.Core

// One record in the history list (canvas card): chevron for versions, tags, source with length,
// time, number of versions, two lines of text, heart, copy and the ⋯ menu. In the archive it shows
// the record (grey when only a version was deleted), its deleted versions and two held buttons.
Rectangle {
    id: card
    required property var model
    required property int index
    property var page

    readonly property var rid: model.recordId
    readonly property bool archiveTab: HistoryList.tab === "archive"
    readonly property bool open: !!page.expanded[rid]
    property var vers: []
    function loadVersions() { vers = History.versions(rid, archiveTab) }
    property double openedAt: 0
    onOpenChanged: if (open) { openedAt = Date.now(); loadVersions() }
    onRidChanged: vh.jump(versWrap.full)
    Connections { target: History; function onChanged() { if (card.open || card.archiveTab) card.loadVersions() } }
    Component.onCompleted: if (archiveTab || open) loadVersions()
    ListView.onReused: { if (archiveTab || open) loadVersions() }

    radius: 14
    color: Theme.surface
    // Pinned records carry an accent outline (canvas).
    border.color: model.pinned && !archiveTab ? Theme.accent : open || hover.hovered ? Theme.border2 : Theme.border
    // the canvas "vanish": dust at once, the place folds at 0.8 s (0.45 s, cubic-bezier .3 1.1 .4 1),
    // the action runs at 1.28 s
    property real fold: 0
    property bool vanishing: false
    implicitHeight: (archiveTab ? arch.implicitHeight : col.implicitHeight) * (1 - fold)
    clip: fold > 0
    NumberAnimation on fold { id: foldA; running: false; from: 0; to: 1; duration: 450; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 1.1, 0.4, 1, 1, 1] }
    Timer { id: foldT; interval: 800; onTriggered: foldA.start() }
    property var pendingAction: null
    Timer { id: actT; interval: 1280; onTriggered: { const a = card.pendingAction; card.pendingAction = null; card.vanishing = false; card.opacity = 1; card.fold = 0; if (a) a() } }
    function vanish(action) {
        if (vanishing) return
        vanishing = true
        pendingAction = action
        const win = card.Window.window
        if (Motion.level === 0 || !win || !win.dust) { vanishing = false; pendingAction = null; if (action) action(); return }
        if (Motion.level === 1) { fadeA.start(); foldT.start(); actT.start(); return }
        card.grabToImage(function (r) {
            const p = card.mapToItem(win.contentItem, 0, 0)
            win.dust.burst(r.image, Qt.rect(p.x, p.y, card.width, card.height))
            card.opacity = 0
            foldT.start()
            actT.start()
        })
    }
    NumberAnimation { id: fadeA; target: card; property: "opacity"; to: 0; duration: 220 }
    Connections { target: card.page; function onVanishIds(ids) { if (ids.indexOf(card.rid) >= 0) card.vanish(null) } }
    HoverHandler { id: hover }

    readonly property var k: page.kinds[model.source] || page.kinds.text
    readonly property bool greyParent: archiveTab && !model.archived

    ColumnLayout {
        id: col
        width: parent.width
        spacing: 0
        visible: !card.archiveTab

        // ---------- record row
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 12
            Layout.topMargin: 14
            Layout.bottomMargin: card.archiveTab ? 8 : 14
            spacing: 10
            opacity: card.greyParent ? 0.45 : 1

            Tick {
                visible: card.page.selecting && !card.archiveTab
                checked: !!card.page.picked["r" + card.rid]
                onClicked: card.page.toggle("r" + card.rid, { record: card.rid })
                Accessible.name: qsTr("Select the whole record")
            }
            AbstractButton {
                id: chev
                visible: !card.archiveTab
                Layout.alignment: Qt.AlignTop
                implicitWidth: 32; implicitHeight: 32
                enabled: card.model.versionCount > 0
                opacity: enabled ? 1 : 0.3
                hoverEnabled: true
                onClicked: {
                    const e = Object.assign({}, card.page.expanded)
                    if (e[card.rid]) delete e[card.rid]; else e[card.rid] = true
                    card.page.expanded = e
                }
                Accessible.name: card.open ? qsTr("Hide versions") : qsTr("Show versions")
                background: Rectangle { radius: 8; color: card.model.versionCount > 0 ? Theme.surface2 : "transparent" }   // History:383 (D-044)
                contentItem: Item {
                    Icon {
                        anchors.centerIn: parent
                        name: "chevron-down"; size: 16; color: Theme.muted
                        rotation: card.open ? 0 : -90
                        Behavior on rotation { enabled: Motion.level > 0; NumberAnimation { duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.3, 1.5, 0.5, 1, 1, 1] } }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: card.model.tags
                        TagFold { required property var modelData; small: true; name: modelData.name; colorName: modelData.color }
                    }
                    // source pill: icon, kind, length
                    Rectangle {
                        radius: 8
                        implicitHeight: 24
                        implicitWidth: srcRow.implicitWidth + 18
                        color: Theme.dark ? "#20242c" : "#efede8"
                        border.color: Theme.border
                        RowLayout {
                            id: srcRow
                            anchors.centerIn: parent
                            spacing: 6
                            Icon { name: card.k.icon; size: 13; color: Theme.text2 }   // History .srcpill (D-043)
                            Text { text: card.k.label; color: Theme.text2; font.pixelSize: 12; font.weight: Font.DemiBold }
                            Rectangle { visible: card.model.durationMs > 0; width: 1; height: 12; color: Theme.border2 }
                            Text { visible: card.model.durationMs > 0; text: card.page.mmss(card.model.durationMs); color: Theme.text; font.pixelSize: 12; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                        }
                    }
                    RowLayout {
                        spacing: 5
                        Icon { name: "clock"; size: 12; color: Theme.muted }
                        Text { text: card.page.timeLabel(card.model.created, card.model.pinned); color: Theme.muted; font.pixelSize: 12; font.features: { "tnum": 1 } }
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        visible: card.model.versionCount > 0 && !card.archiveTab
                        radius: 11
                        implicitHeight: 22
                        implicitWidth: verRow.implicitWidth + 16
                        color: Qt.alpha(Theme.accent, 0.12)
                        RowLayout { id: verRow; anchors.centerIn: parent; spacing: 5
                            Icon { name: "layers"; size: 12; color: Theme.accentText }
                            Text { text: card.model.versionCount; color: Theme.accentText; font.pixelSize: 12; font.weight: Font.DemiBold } }
                    }
                    Text {
                        visible: card.greyParent
                        text: qsTr("stays in the history")
                        color: Theme.muted; font.pixelSize: 12
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: card.model.text
                    color: openArea.containsMouse ? (Theme.dark ? "white" : "black") : Theme.text
                    font.pixelSize: 15
                    lineHeight: 1.5
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    MouseArea {
                        id: openArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.page.openDetail(card.rid, null)
                    }
                }
            }

            // actions
            AbstractButton {
                id: fav
                visible: !card.archiveTab
                Layout.alignment: Qt.AlignTop
                implicitWidth: 38; implicitHeight: 38
                hoverEnabled: true
                onClicked: History.setFavorite(card.rid, !card.model.favorite)
                Accessible.name: card.model.favorite ? qsTr("Remove from favourites") : qsTr("Add to favourites")
                ToolTip.visible: hovered; ToolTip.delay: 600; ToolTip.text: Accessible.name
                background: Rectangle {
                    radius: 10
                    color: card.model.favorite ? Qt.alpha("#f87171", 0.1) : "transparent"
                    border.color: card.model.favorite || fav.hovered ? Qt.alpha("#f87171", 0.45) : Theme.border
                }
                contentItem: Item {
                    Icon {
                        anchors.centerIn: parent
                        name: "heart"; size: 17
                        filled: card.model.favorite
                        color: card.model.favorite || fav.hovered ? "#f87171" : Theme.muted
                        scale: card.model.favorite ? 1 : 0.92
                        Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.OutBack; easing.overshoot: 3 } }
                    }
                }
            }
            CopyButton {
                visible: !card.archiveTab
                Layout.alignment: Qt.AlignTop
                // the full text is read from the database only when it is copied (D-091)
                textProvider: () => History.record(card.rid).text || card.model.text
            }
            AbstractButton {
                id: more
                visible: !card.archiveTab
                Layout.alignment: Qt.AlignTop
                implicitWidth: 38; implicitHeight: 38
                hoverEnabled: true
                onClicked: menu.toggle()
                Accessible.name: qsTr("More actions")
                scale: pressed ? 0.97 : 1
                PressBehavior on scale {}
                // History:216, :377 — open: fill #2a2f38, border #3a404b; the dots in #c9ced6 (D-041)
                background: Rectangle {
                    radius: 10
                    color: menu.isOpen ? Theme.border : more.hovered ? Theme.surface3 : "transparent"
                    border.color: menu.isOpen ? Theme.border2 : Theme.border
                    Behavior on color { enabled: !Theme.changing; ColorAnimation { duration: 220 } }
                }
                contentItem: Item { Icon { anchors.centerIn: parent; name: "ellipsis"; size: 16; color: Theme.text2 } }
                // the spring menu of the canvas (data-ms-dd, D-003): right 0, top 44, 236 wide
                SpringMenu {
                    id: menu
                    alignRight: true
                    gap: 6
                    menuWidth: 236
                    shadowAlpha: 0.5
                    model: [
                        { value: "pin", label: card.model.pinned ? qsTr("Unpin") : qsTr("Pin to the top"), icon: "pin" },
                        { value: "fav", label: card.model.favorite ? qsTr("Remove from favourites") : qsTr("Add to favourites"), icon: "heart" },
                        { value: "tags", label: qsTr("Tags…"), icon: "tag" },
                        { value: "edit", label: qsTr("Edit"), icon: "square-pen" },
                        { value: "open", label: qsTr("Open in full"), icon: "maximize-2" },
                        { value: "archive", label: qsTr("Move to archive"), icon: "archive", color: Theme.dark ? "#f2a3a3" : "#b91c1c" }
                    ]
                    onPicked: (m) => {
                        if (m === "pin") History.setPinned(card.rid, !card.model.pinned)
                        else if (m === "fav") History.setFavorite(card.rid, !card.model.favorite)
                        else if (m === "tags") card.page.tagEditorFor(card.rid, card.model.tags)
                        else if (m === "edit") card.page.openInEditor(History.record(card.rid), null)
                        else if (m === "open") card.page.openDetail(card.rid, null)
                        else if (m === "archive") card.vanish(() => History.archiveRecord(card.rid))
                    }
                }
            }
        }

        // ---------- versions of the expanded card (canvas data-ms-autoh, D-040): the height follows
        // on a 260/24 spring, the rows come in one after another (opacity, 6 px rise and a 4 px blur,
        // 380 ms cubic-bezier(.16,1,.3,1), 45 ms apart)
        Item {
            id: versWrap
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(0, vh.value)
            readonly property real full: card.open && card.vers.length > 0 ? versCol.implicitHeight + 14 : 0
            Spring { id: vh; stiffness: 260; damping: 24; to: versWrap.full }
            visible: vh.value > 0.5
            clip: vh.moving || !card.open
        ColumnLayout {
            id: versCol
            width: parent.width - (card.page.selecting ? 88 : 58) - 16
            x: card.page.selecting ? 88 : 58      // History:389 childIndent (D-045)
            spacing: 8
            Repeater {
                model: card.vers
                Rectangle {
                    id: vr
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    implicitHeight: vrow.implicitHeight + 24
                    radius: 12
                    color: Theme.dark ? "#1c2027" : "#f4f2ee"
                    property real rv: 1
                    opacity: rv
                    transform: Translate { y: (1 - vr.rv) * 6 }
                    layer.enabled: vr.rv < 1 && Motion.level >= 2
                    layer.effect: MultiEffect { blurEnabled: true; blurMax: 4; blur: 1 - vr.rv; autoPaddingEnabled: true }
                    SequentialAnimation {
                        id: revealA
                        PauseAnimation { duration: vr.index * 45 }
                        NumberAnimation { target: vr; property: "rv"; to: 1; duration: 380; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1, 0.3, 1, 1, 1] }
                    }
                    Component.onCompleted: if (Motion.level > 0 && Date.now() - card.openedAt < 500) { rv = 0; revealA.start() }
                    RowLayout {
                        id: vrow
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.margins: 12; anchors.leftMargin: 14
                        spacing: 12
                        Tick {
                            visible: card.page.selecting && !card.archiveTab
                            checked: !!card.page.picked["v" + vr.modelData.id]
                            onClicked: card.page.toggle("v" + vr.modelData.id, { version: vr.modelData.id })
                            Accessible.name: qsTr("Select this version")
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            RowLayout {
                                spacing: 8
                                Rectangle {
                                    readonly property var kk: card.page.kinds[vr.modelData.kind] || card.page.kinds.edit
                                    radius: 11; implicitHeight: 22; implicitWidth: kt.implicitWidth + 18; color: kk.bg
                                    Text { id: kt; anchors.centerIn: parent; text: parent.kk.label; color: parent.kk.fg; font.pixelSize: 12; font.weight: Font.DemiBold }
                                }
                                Rectangle {
                                    radius: 7; implicitHeight: 22; implicitWidth: ntRow.implicitWidth + 17
                                    color: Theme.dark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0, 0, 0, 0.03); border.color: Theme.border
                                    RowLayout {
                                        id: ntRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Icon {
                                            size: 12; color: Theme.text2
                                            name: ({ paraphrase: "sliders-horizontal", translate: "languages", fix: "check-check", edit: "square-pen" })[vr.modelData.kind] || "square-pen"
                                        }
                                        Text { text: card.page.note(vr.modelData); color: Theme.text2; font.pixelSize: 12 }
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                RowLayout {
                                    spacing: 5
                                    Icon { name: "clock"; size: 12; color: Theme.muted }
                                    Text { text: new Date(vr.modelData.created).toLocaleTimeString(Qt.locale(), "HH:mm"); color: Theme.muted; font.pixelSize: 12; font.features: { "tnum": 1 } }
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: vr.modelData.text
                                // History:238: #dfe2e8, line-height 1.5, the whole text (D-042)
                                color: Theme.dark ? "#dfe2e8" : Theme.text; font.pixelSize: 14
                                lineHeight: 1.5
                                wrapMode: Text.Wrap
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.page.openDetail(card.rid, vr.modelData) }
                            }
                        }
                        CopyButton { visible: !card.archiveTab; Layout.alignment: Qt.AlignTop; textToCopy: vr.modelData.text }
                    }
                }
            }
        }
        }

    }

    // ---------- the archive (canvas History, Архив): one line for the record, a line for each
    // deleted version hanging from it, how long until they go, and two held buttons.
    function daysLeft(at) {
        if (Settings.archiveDays <= 0 || !at) return -1
        return Math.max(0, Settings.archiveDays - Math.floor((Date.now() - new Date(at)) / 86400000))
    }
    component WarnPill: Rectangle {
        property int days: -1
        visible: days >= 0
        // the last days in red, as on the canvas
        readonly property bool soon: days <= 3
        radius: height / 2
        implicitHeight: wt.implicitHeight + 8
        implicitWidth: wt.implicitWidth + 20
        color: soon ? (Theme.dark ? "#5a2a2a" : "#fde2e2") : (Theme.dark ? "#2a2f38" : "#ebe9e3")
        Text { id: wt; anchors.centerIn: parent; text: qsTr("Deleted in %1 d.").arg(parent.days); color: parent.soon ? (Theme.dark ? "#f2a3a3" : "#b91c1c") : Theme.text2; font.pixelSize: 12; font.weight: Font.DemiBold }
    }
    ColumnLayout {
        id: arch
        visible: card.archiveTab
        width: parent.width
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 16
            Layout.topMargin: 14
            Layout.bottomMargin: 14
            spacing: 12
            opacity: card.greyParent ? 0.45 : 1
            Rectangle {
                radius: height / 2
                implicitHeight: kindT.implicitHeight + 6
                implicitWidth: kindT.implicitWidth + 18
                color: Theme.dark ? "#2a2f38" : "#ebe9e3"
                Text { id: kindT; anchors.centerIn: parent; text: card.k.label; color: Theme.text2; font.pixelSize: 12; font.weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                text: card.model.text.replace(/\s+/g, " ")
                color: Theme.text; font.pixelSize: 15
                elide: Text.ElideRight
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.page.openDetail(card.rid, null) }
            }
            WarnPill { visible: card.model.archived && days >= 0; days: card.daysLeft(card.model.archivedAt) }
            Text { visible: card.greyParent; text: qsTr("stays in the history"); color: Theme.muted; font.pixelSize: 12 }
        }
        Repeater {
            model: card.archiveTab ? card.vers.filter(v => v.archived || card.model.archived) : []
            Rectangle {
                id: av
                required property var modelData
                readonly property var kk: card.page.kinds[modelData.kind] || card.page.kinds.edit
                Layout.fillWidth: true
                Layout.leftMargin: 44
                Layout.rightMargin: 16
                Layout.bottomMargin: 14
                implicitHeight: avRow.implicitHeight + 24
                radius: 12
                color: Theme.surface2
                // the hook from the record above (canvas: 14×32, left and bottom borders, rounded corner)
                Item {
                    x: -22; y: -10; width: 14; height: 32
                    clip: true
                    Rectangle { x: 0; y: -10; width: 30; height: 42; radius: 8; color: "transparent"; border.width: 1.5; border.color: Theme.border2 }
                }
                RowLayout {
                    id: avRow
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14; anchors.rightMargin: 14
                    spacing: 12
                    Rectangle {
                        radius: height / 2
                        implicitHeight: akt.implicitHeight + 6
                        implicitWidth: akt.implicitWidth + 18
                        color: av.kk.bg
                        Text {
                            id: akt
                            anchors.centerIn: parent
                            text: av.kk.label + (av.modelData.kind === "translate" ? " " + card.page.note(av.modelData) : "")
                            color: av.kk.fg; font.pixelSize: 12; font.weight: Font.DemiBold
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: av.modelData.text.replace(/\s+/g, " ")
                        color: Theme.text; font.pixelSize: 14
                        elide: Text.ElideRight
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.page.openDetail(card.rid, av.modelData) }
                    }
                    WarnPill { days: card.daysLeft(av.modelData.archivedAt || card.model.archivedAt) }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 14
            spacing: 8
            Item { Layout.fillWidth: true }
            HoldButton {
                fullWidth: 262
                label: qsTr("Hold to restore")
                iconName: "rotate-ccw"
                fillColor: Theme.accent
                onActivated: card.vanish(() => {
                    if (card.model.archived) History.restoreRecord(card.rid)
                    else for (const v of card.vers) if (v.archived) History.restoreVersion(v.id)
                })
            }
            HoldButton {
                fullWidth: 262
                label: qsTr("Hold to delete")
                iconName: "delete"
                // canvas: transparent, a dark red border and pale red words, red fill
                tone: Theme.dark ? "#f2a3a3" : "#b91c1c"
                borderColor: Theme.dark ? "#5a2a2a" : "#f3c4c4"
                fillColor: "#dc2626"
                onActivated: card.vanish(() => {
                    if (card.model.archived) History.deleteRecord(card.rid)
                    else for (const v of card.vers) if (v.archived) History.deleteVersion(v.id)
                })
            }
        }
    }
}
