import QtQuick
import QtQuick.Controls.Basic
import VoiceToText.Core

// Themed scroll bar (canvas: thin, rounded, dark in the dark theme): 6 px, 10 px while hovered or
// dragged, hidden when everything fits.
ScrollBar {
    id: sb
    // A ScrollView places only its own default bars: put this one along the right edge ourselves.
    x: parent ? parent.width - width : 0
    y: 0
    height: parent ? parent.height : 0
    implicitWidth: 14
    padding: 3
    minimumSize: 0.08
    policy: size < 1 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
    contentItem: Rectangle {
        implicitWidth: sb.hovered || sb.pressed ? 8 : 5
        radius: width / 2
        color: sb.pressed ? Theme.accentText : sb.hovered ? (Theme.dark ? "#4a505c" : "#b9b5ac") : Theme.border2
        opacity: 1
        Behavior on implicitWidth { NumberAnimation { duration: 150 } }
    }
    background: Item {}
}
