import QtQuick
import VoiceToText.Core

// The part strip under the wave (kit.js data-ms-recbar): one segment per part length over 15:00,
// filled as recording goes; a finished part turns to the accent once it is recognized and gives a
// small vertical pop. From 10:00 everything is yellow, from 14:00 red.
Row {
    id: bar
    property real sec: 0
    property int seg: 60
    property real max: 900
    property color color: Theme.accentText
    property color doneColor: Theme.accentText
    property bool warn: false
    property real recognizedSec: 0   // audio recognized so far
    spacing: 3
    height: 6

    Repeater {
        model: Math.round(bar.max / bar.seg)
        Rectangle {
            id: segItem
            required property int index
            width: (bar.width - bar.spacing * (Math.round(bar.max / bar.seg) - 1)) / Math.round(bar.max / bar.seg)
            height: 6
            radius: 3
            color: Theme.border
            clip: true
            readonly property real fill: Math.max(0, Math.min(1, (bar.sec - index * bar.seg) / bar.seg))
            readonly property bool recognized: fill >= 1 && bar.recognizedSec >= Math.min(bar.sec, (index + 1) * bar.seg) - 0.5
            Spring { id: len; stiffness: 160; damping: 22; to: segItem.fill }
            Spring { id: done; stiffness: 260; damping: 24; to: segItem.recognized && !bar.warn ? 1 : 0 }
            Spring { id: pop; stiffness: 500; damping: 14; to: 1; value: 1 }
            onRecognizedChanged: if (recognized && Motion.level > 0) { pop.value = 0.7; pop.velocity = 6 }
            transform: Scale { origin.y: 3; yScale: pop.value }
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, len.value))
                height: parent.height
                radius: 3
                color: Qt.tint(bar.color, Qt.alpha(bar.doneColor, Math.max(0, Math.min(1, done.value))))
            }
        }
    }
}
