import QtQuick
import QtQuick.Layouts
import VoiceToText.Core

// A Lucide icon tinted with `color`. Icons with an animated version (Lucide Animated, canvas
// motion kit) play it while the button or link around them is hovered or focused; the others
// come from resources/icons/lucide. Fit and centred in its box (Windows display scaling).
Item {
    id: root
    property string name
    property color color: "black"
    property int size: 18
    property bool filled: false
    // Plays the animation; by default it follows the nearest button around the icon.
    property bool active: host ? (host.hovered === true || host.visualFocus === true) : false
    property var host: null
    width: size
    height: size
    implicitWidth: size
    implicitHeight: size
    Layout.preferredWidth: size
    Layout.preferredHeight: size
    Layout.alignment: Qt.AlignVCenter

    Component.onCompleted: {
        // kit: el.closest("button, a")
        for (let p = parent; p; p = p.parent)
            if (p.hovered !== undefined && p.pressed !== undefined) { host = p; break }
    }

    AnimIcon {
        id: anim
        anchors.fill: parent
        name: root.name
        color: root.color
        filled: root.filled
        active: root.active
        visible: valid
    }
    Image {
        anchors.fill: parent
        visible: !anim.valid
        sourceSize: Qt.size(root.size * 3, root.size * 3)
        fillMode: Image.PreserveAspectFit
        horizontalAlignment: Image.AlignHCenter
        verticalAlignment: Image.AlignVCenter
        smooth: true
        mipmap: true
        source: !anim.valid && root.name ? "image://icon/" + root.name + "?color=" + encodeURIComponent(root.color.toString()) + (root.filled ? "&fill=1" : "") : ""
    }
}
