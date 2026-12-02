import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import VoiceToText.Core

// The menu of the canvas Spring Dropdown (motion kit data-ms-dd, kit:140-250), shared by every
// menu of the app (D-003): the field dropdowns, the text language, the card "⋯" and the panel gear.
// - height on a 300/23 spring, opacity on 400/34, widens from 90 % (scaleX .9 → 1);
// - rows fall in one after another (0.05 s + 0.045 s each, 300/24, 14 px), leave in reverse (0.02 s);
// - the hover highlight has two edges: the leading one on 620/36, the trailing one on 200/20;
// - ticks draw themselves (260/26); with ticks a pick closes the menu 0.24 s later;
// - shadow 0 18px 44px; it opens upward when there is no room below.
// Declare it inside the trigger: model [{ label, value, icon?, color?, tick?, note? }],
// openMenu() / closeMenu() / toggle(). A footer (e.g. the panel colours) comes in as the last row.
Popup {
    id: m
    property var model: []
    property var current: undefined           // the value with the tick (ticks: true)
    property bool ticks: false
    property string note: ""                  // a muted line under the rows (canvas data-ms-row)
    property Component footer: null
    property real menuWidth: -1               // -1: as wide as the rows need, at least minWidth
    property real minWidth: 0
    property bool alignRight: false
    property real gap: 6                      // between the trigger and the menu
    property real shadowAlpha: 0.35
    property color menuColor: Theme.menu
    property color borderColor: Theme.border2
    // sizes: the window menus (6 / 38 / 14 / 16 / 14) and the panel ones (5 / 34 / 13 / 15 / 13)
    property real pad: 6
    property real rowHeight: 38
    property int fontSize: 14
    property int iconSize: 16
    property real radius: 14
    property real rowRadius: 10
    property real rowSide: 10
    property int tickSize: 16
    property color iconColor: "transparent"   // transparent: the row's own colour
    property bool isOpen: false
    readonly property int count: rows.count
    readonly property int hoverIndex: hov
    signal picked(var value)

    readonly property Item trigger: parent
    readonly property real fullHeight: menuCol.implicitHeight + pad * 2

    function openMenu() {
        if (isOpen) return
        upward = shouldOpenUp()
        isOpen = true
        closeLater.stop()
        open()
        let sel = -1
        if (ticks) for (let i = 0; i < model.length; ++i) if (model[i].value === current) sel = i
        hover(sel >= 0 ? sel : 0, true)
        for (let i = 0; i < rows.count; ++i) rows.itemAt(i).show(true, 50 + i * 45)
        extras.show(true, 50 + rows.count * 45)
    }
    function closeMenu() {
        if (!isOpen) return
        isOpen = false
        hov = -1
        hO.to = 0
        const n = rows.count + (extras.used ? 1 : 0)
        for (let i = 0; i < rows.count; ++i) rows.itemAt(i).show(false, (n - 1 - i) * 20)
        extras.show(false, 0)
        close()          // the exit transition keeps it up while the springs fold it
    }
    function toggle() { isOpen ? closeMenu() : openMenu() }
    function moveHover(d) { hover(Math.max(0, Math.min(rows.count - 1, hov + d))) }
    function activate() { if (isOpen && hov >= 0) rows.itemAt(hov).choose() }

    // ---- springs
    Spring { id: hS; stiffness: 300; damping: 23; to: m.isOpen ? m.fullHeight : 0 }
    Spring { id: oS; stiffness: 400; damping: 34; to: m.isOpen ? 1 : 0 }
    Spring { id: hT; stiffness: 620; damping: 36 }
    Spring { id: hB; stiffness: 620; damping: 36 }
    Spring { id: hO; stiffness: 400; damping: 32; to: 0 }
    property int hov: -1
    function hover(i, snap) {
        if (i < 0 || i >= rows.count || (i === hov && !snap)) return
        const r = rows.itemAt(i), top = r.y, bot = r.y + r.height
        if (snap || hov < 0) { hT.to = top; hB.to = bot; hT.jump(top); hB.jump(bot) }
        else {
            const down = i > hov
            ;(down ? hB : hT).stiffness = 620; (down ? hB : hT).damping = 36
            ;(down ? hT : hB).stiffness = 200; (down ? hT : hB).damping = 20
            hT.to = top; hB.to = bot
        }
        hov = i
        hO.to = 1
    }

    property bool upward: false
    function shouldOpenUp() {
        const win = trigger ? trigger.Window.window : null
        if (!win) return false
        const p = trigger.mapToItem(null, 0, 0)
        const need = fullHeight + gap + 2
        return p.y + trigger.height + need > win.height && p.y - need > 0
    }

    x: alignRight && trigger ? trigger.width - width : 0
    y: upward ? -height - gap : (trigger ? trigger.height : 0) + gap
    width: menuWidth > 0 ? menuWidth : Math.max(minWidth, menuCol.implicitWidth + pad * 2)
    height: Math.max(0, hS.value)
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
    // a press outside or Escape: fold it the same way
    onAboutToHide: closeMenu()
    enter: null
    // stays up while the springs fold it
    exit: Transition { PauseAnimation { duration: Motion.level === 0 ? 0 : 420 } }
    opacity: Math.max(0, Math.min(1, oS.value))

    background: Item {
        transform: Scale {
            origin.x: m.width / 2
            xScale: 0.9 + 0.1 * Math.max(0, Math.min(1.06, hS.value / Math.max(1, m.fullHeight)))
        }
        // shadow 0 18px 44px rgba(0,0,0,.35) (Main, panel) / .5 (History, Settings)
        MultiEffect {
            source: face
            anchors.fill: face
            visible: Motion.level >= 2 && m.height > 1
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, m.shadowAlpha)
            blurMax: 44
            shadowBlur: 1
            shadowVerticalOffset: 18
            shadowScale: 0.96
            autoPaddingEnabled: true
        }
        Rectangle {
            id: face
            anchors.fill: parent
            radius: m.radius
            color: m.menuColor
            border.color: m.borderColor
            // the whole card takes the press, gaps between rows included: nothing goes to what is under it (B-003)
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        }
    }
    contentItem: Item {
        clip: true
        // hover highlight
        Rectangle {
            x: m.pad; width: parent.width - m.pad * 2
            readonly property real ht: Math.min(hT.value, hB.value - 16)
            y: m.pad + ht
            height: Math.max(hB.value, ht + 16) - ht
            radius: m.rowRadius
            color: Theme.dark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.06)
            opacity: Math.max(0, Math.min(1, hO.value)) * m.opacity
        }
        Column {
            id: menuCol
            x: m.pad; y: m.pad
            width: m.width - m.pad * 2
            Repeater {
                id: rows
                model: m.model
                AbstractButton {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool hasTick: m.ticks || modelData.tick !== undefined
                    readonly property bool sel: m.ticks ? m.current === modelData.value : !!modelData.tick
                    readonly property color tone: modelData.color || Theme.text
                    width: menuCol.width
                    implicitWidth: rowRow.implicitWidth + m.rowSide * 2 + (hasTick ? m.tickSize + 10 : 0) + (rowNote.text ? rowNote.implicitWidth + 10 : 0)
                    height: m.rowHeight
                    hoverEnabled: true
                    onHoveredChanged: if (hovered && m.isOpen) m.hover(index)
                    onClicked: choose()
                    Accessible.role: m.ticks ? Accessible.ListItem : Accessible.MenuItem
                    Accessible.name: modelData.label
                    function choose() {
                        if (!m.isOpen) return
                        m.picked(modelData.value)
                        if (m.ticks) closeLater.restart(); else m.closeMenu()
                    }
                    Spring { id: rs; stiffness: 300; damping: 24 }
                    Spring { id: ks; stiffness: 260; damping: 26; to: row.sel ? 1 : 0 }
                    Timer { id: rowT; property bool on: false; onTriggered: rs.to = on ? 1 : 0 }
                    function show(on, ms) { rowT.on = on; rowT.interval = Math.max(1, ms); rowT.restart() }
                    opacity: Math.max(0, Math.min(1, rs.value))
                    transform: Translate { y: (rs.value - 1) * (m.upward ? -14 : 14) }
                    background: null
                    contentItem: Item {
                        Row {
                            id: rowRow
                            x: m.rowSide
                            spacing: 10
                            anchors.verticalCenter: parent.verticalCenter
                            Icon {
                                visible: !!row.modelData.icon
                                name: row.modelData.icon || "check"; size: m.iconSize
                                color: m.iconColor.a > 0 ? m.iconColor : row.tone
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text { text: row.modelData.label; color: row.tone; font.pixelSize: m.fontSize; anchors.verticalCenter: parent.verticalCenter }
                        }
                        Text {
                            id: rowNote
                            text: row.modelData.note || ""
                            visible: text.length > 0
                            x: parent.width - width - m.rowSide - (row.hasTick ? m.tickSize + 6 : 0)
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.muted; font.pixelSize: 11
                        }
                        DrawCheck {
                            visible: row.hasTick
                            x: parent.width - width - m.rowSide
                            anchors.verticalCenter: parent.verticalCenter
                            width: m.tickSize; height: m.tickSize
                            lineWidth: m.tickSize < 16 ? 2.4 : 2.2
                            color: Theme.accentText
                            progress: ks.value
                        }
                    }
                }
            }
            // the note line or a footer: the last row, it falls in after the others
            Item {
                id: extras
                readonly property bool used: m.note.length > 0 || m.footer !== null
                visible: used
                width: menuCol.width
                implicitWidth: noteText.visible ? 0 : (footLoader.item ? footLoader.item.implicitWidth : 0)
                height: noteText.visible ? noteText.implicitHeight : footLoader.height
                Spring { id: ns; stiffness: 300; damping: 24 }
                Timer { id: noteT; property bool on: false; onTriggered: ns.to = on ? 1 : 0 }
                function show(on, ms) { noteT.on = on; noteT.interval = Math.max(1, ms); noteT.restart() }
                opacity: Math.max(0, Math.min(1, ns.value))
                transform: Translate { y: (ns.value - 1) * (m.upward ? -14 : 14) }
                Text {
                    id: noteText
                    visible: m.note.length > 0
                    width: parent.width
                    topPadding: 8; leftPadding: 10; rightPadding: 10; bottomPadding: 4
                    wrapMode: Text.Wrap
                    text: m.note
                    color: Theme.muted; font.pixelSize: 12; lineHeight: 1.45
                }
                Loader {
                    id: footLoader
                    width: parent.width
                    sourceComponent: m.note.length > 0 ? null : m.footer
                }
            }
        }
    }
    // canvas: a pick closes the menu 0.24 s later, after the tick has drawn
    Timer { id: closeLater; interval: 240; onTriggered: m.closeMenu() }
}
