import QtQuick
import QtQuick.Layouts

// A Lucide icon from resources/icons/lucide, tinted with `color`.
Image {
    id: root
    property string name
    property color color: "black"
    property int size: 18
    width: size
    height: size
    Layout.preferredWidth: size
    Layout.preferredHeight: size
    sourceSize: Qt.size(size * 3, size * 3)
    smooth: true
    mipmap: true
    source: name ? "image://icon/" + name + "?color=" + encodeURIComponent(color.toString()) : ""
}
