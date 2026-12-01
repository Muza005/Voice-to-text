import QtQuick
import QtQuick.Shapes

// Tag "arrow with a folded corner" (design/components/tag-fold.md): a 45° rounded tip on the left,
// a straight right edge with 3 px rounding, the top right corner cut and folded (tag colour 40 %
// darker). md = 24 px in lists (a button), sm = 18 px on cards. On hover the corner unfolds.
Item {
    id: tag
    property string name
    property string colorName: "indigo"
    property bool small: false
    property bool active: false
    property bool dim: false
    property bool interactive: !small
    signal clicked()

    readonly property var tagPalette: ({
        indigo: "#534CE0", purple: "#8A43D6", blue: "#2F6FD6", teal: "#127F8A", green: "#13805F",
        amber: "#A8620A", orange: "#C2560F", red: "#D23F3F", pink: "#C2417F", graphite: "#5B6478",
        // colours of the first database schema
        coral: "#C2560F", plum: "#8A43D6"
    })
    readonly property color base: tagPalette[colorName] || tagPalette.indigo
    readonly property real h: small ? 18 : 24
    readonly property real foldMax: small ? 6 : 8
    property real fold: area.containsMouse && interactive ? 0 : foldMax
    Behavior on fold { NumberAnimation { duration: 300; easing.type: Easing.OutQuint } }

    implicitHeight: h
    implicitWidth: label.implicitWidth + (small ? 14 + 11 : 20 + 16)
    opacity: dim ? (area.containsMouse ? 0.8 : 0.45) : 1
    Behavior on opacity { NumberAnimation { duration: 200 } }

    readonly property color fill: area.containsMouse && interactive ? Qt.tint(base, Qt.rgba(1, 1, 1, 0.12)) : base

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        // Body with the tip and the cut corner.
        ShapePath {
            id: bodyPath
            strokeWidth: -1
            fillColor: tag.fill
            readonly property real w: tag.width
            readonly property real hh: tag.h
            readonly property real f: tag.fold
            startX: bodyPath.hh / 2 + 1; startY: 0
            PathLine { x: bodyPath.w - Math.max(bodyPath.f, 3); y: 0 }
            PathArc { x: bodyPath.w; y: Math.max(bodyPath.f, 3); radiusX: bodyPath.f > 0 ? 0 : 3; radiusY: bodyPath.f > 0 ? 0 : 3 }
            PathLine { x: bodyPath.w; y: bodyPath.hh - 3 }
            PathArc { x: bodyPath.w - 3; y: bodyPath.hh; radiusX: 3; radiusY: 3 }
            PathLine { x: bodyPath.hh / 2 + 1; y: bodyPath.hh }
            PathQuad { x: bodyPath.hh / 2 - 1; y: bodyPath.hh - 1; controlX: bodyPath.hh / 2 - 0.2; controlY: bodyPath.hh }
            PathLine { x: 1; y: bodyPath.hh / 2 + 1 }
            PathQuad { x: 1; y: bodyPath.hh / 2 - 1; controlX: 0; controlY: bodyPath.hh / 2 }
            PathLine { x: bodyPath.hh / 2 - 1; y: 1 }
            PathQuad { x: bodyPath.hh / 2 + 1; y: 0; controlX: bodyPath.hh / 2 - 0.2; controlY: 0 }
        }
        // The fold: a darker triangle in the cut.
        ShapePath {
            id: foldPath
            strokeWidth: -1
            fillColor: Qt.darker(tag.base, 1.67)
            readonly property real w: tag.width
            readonly property real f: tag.fold
            startX: foldPath.w - foldPath.f; startY: 0
            PathLine { x: foldPath.w; y: foldPath.f }
            PathLine { x: foldPath.w - foldPath.f + 1.5; y: foldPath.f }
            PathQuad { x: foldPath.w - foldPath.f; y: foldPath.f - 1.5; controlX: foldPath.w - foldPath.f; controlY: foldPath.f }
            PathLine { x: foldPath.w - foldPath.f; y: 0 }
        }
    }
    Text {
        id: label
        x: small ? 14 : 20
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: small ? 0 : 1
        text: tag.name
        color: "white"
        font.pixelSize: small ? 10 : 11
        font.weight: Font.DemiBold
    }
    MouseArea {
        id: area
        anchors.fill: parent
        enabled: tag.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tag.clicked()
    }
    Accessible.role: interactive ? Accessible.Button : Accessible.StaticText
    Accessible.name: name
}
