import QtQuick
import QtQuick.Layouts

// A Lucide icon from resources/icons/lucide, tinted with `color`.
// Fit and centred in its box: with Windows display scaling Qt may hand the image over at another
// size, and a stretched or top-left image then looks shifted.
Image {
    id: root
    property string name
    property color color: "black"
    property int size: 18
    property bool filled: false
    width: size
    height: size
    Layout.preferredWidth: size
    Layout.preferredHeight: size
    Layout.alignment: Qt.AlignVCenter
    sourceSize: Qt.size(size * 3, size * 3)
    fillMode: Image.PreserveAspectFit
    horizontalAlignment: Image.AlignHCenter
    verticalAlignment: Image.AlignVCenter
    smooth: true
    mipmap: true
    source: name ? "image://icon/" + name + "?color=" + encodeURIComponent(color.toString()) + (filled ? "&fill=1" : "") : ""
}
