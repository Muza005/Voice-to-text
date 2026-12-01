import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import VoiceToText.Core

// Period picker next to the search (SPEC 6): first click sets the start, second the end.
// Days after today cannot be picked: history looks back.
Popup {
    id: pop
    property date from
    property date to
    property bool hasFrom: false
    signal picked(date from, date to)
    width: 320
    padding: 14
    property int month: new Date().getMonth()
    property int year: new Date().getFullYear()
    readonly property date today: new Date()

    background: Rectangle { radius: 20; color: Theme.surface; border.color: Theme.border2 }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.level === 0 ? 0 : 160 } }

    function sameDay(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate() }
    function dayNum(d) { return Math.floor(new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime() / 86400000) }

    contentItem: ColumnLayout {
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: new Date(pop.year, pop.month, 1).toLocaleDateString(Qt.locale(), "LLLL yyyy")
                color: Theme.text; font.pixelSize: 14; font.weight: Font.DemiBold
                font.capitalization: Font.Capitalize
            }
            IconButton { iconName: "arrow-left"; tip: qsTr("Previous month"); implicitWidth: 32; implicitHeight: 32
                onClicked: { if (pop.month === 0) { pop.month = 11; pop.year-- } else pop.month-- } }
            IconButton { iconName: "arrow-left"; rotation: 180; tip: qsTr("Next month"); implicitWidth: 32; implicitHeight: 32
                enabled: pop.year < pop.today.getFullYear() || pop.month < pop.today.getMonth()
                onClicked: { if (pop.month === 11) { pop.month = 0; pop.year++ } else pop.month++ } }
        }
        DayOfWeekRow {
            Layout.fillWidth: true
            locale: Qt.locale()
            delegate: Text { text: shortName; color: Theme.muted; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; required property string shortName }
        }
        MonthGrid {
            id: grid
            Layout.fillWidth: true
            month: pop.month
            year: pop.year
            locale: Qt.locale()
            spacing: 2
            delegate: AbstractButton {
                id: day
                required property var model
                readonly property date d: model.date
                readonly property bool future: pop.dayNum(d) > pop.dayNum(pop.today)
                readonly property bool inMonth: model.month === pop.month
                readonly property bool isFrom: pop.hasFrom && pop.sameDay(d, pop.from)
                readonly property bool isTo: pop.hasFrom && pop.sameDay(d, pop.to)
                readonly property bool inRange: pop.hasFrom && pop.dayNum(d) >= pop.dayNum(pop.from) && pop.dayNum(d) <= pop.dayNum(pop.to)
                implicitHeight: 36
                enabled: !future && inMonth
                hoverEnabled: true
                onClicked: {
                    if (!pop.picking) {
                        pop.from = d; pop.to = d; pop.hasFrom = true; pop.picking = true
                    } else {
                        if (pop.dayNum(d) < pop.dayNum(pop.from)) { pop.to = pop.from; pop.from = d } else pop.to = d
                        pop.picking = false
                        pop.picked(pop.from, pop.to)
                    }
                }
                background: Rectangle {
                    radius: day.isFrom || day.isTo ? 18 : 8
                    color: day.isFrom || day.isTo ? Theme.accent : day.inRange ? Theme.tint : day.hovered ? Theme.tint : "transparent"
                }
                contentItem: Text {
                    text: day.model.day
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    font.pixelSize: 13; font.weight: Font.Medium
                    color: day.isFrom || day.isTo ? "white" : !day.inMonth ? "transparent" : day.future ? Qt.alpha(Theme.muted, 0.45) : Theme.text
                }
            }
        }
        Text {
            Layout.fillWidth: true
            text: pop.picking ? qsTr("Now pick the last day") : qsTr("Pick the first day, then the last")
            color: Theme.muted; font.pixelSize: 12
        }
    }
    property bool picking: false
}
