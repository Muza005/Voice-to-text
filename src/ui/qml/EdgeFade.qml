import QtQuick

// The .vt-fade mask of the canvas text fields (D-019): the text fades to the pane colour over
// 10 px at the top and at the bottom. Two strips over the field; they take no input.
Item {
    id: f
    property color tone: "transparent"
    Rectangle {
        width: parent.width; height: 10
        gradient: Gradient {
            GradientStop { position: 0; color: f.tone }
            GradientStop { position: 1; color: Qt.alpha(f.tone, 0) }
        }
    }
    Rectangle {
        y: parent.height - 10
        width: parent.width; height: 10
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(f.tone, 0) }
            GradientStop { position: 1; color: f.tone }
        }
    }
}