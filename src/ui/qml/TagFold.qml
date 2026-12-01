import QtQuick
import QtQuick.Shapes
import VoiceToText.Core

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
    // Ghost: the same shape in the app's button style (tinted fill, accent outline and text),
    // used for "Новый тег".
    property bool ghost: false
    readonly property color textColor: ghost ? Theme.accentText : "white"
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

    readonly property color fill: ghost ? (area.containsMouse ? Qt.alpha(Theme.accent, 0.22) : Theme.tint)
                                        : area.containsMouse && interactive ? Qt.tint(base, Qt.rgba(1, 1, 1, 0.12)) : base

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        // Body with the tip and the cut corner.
        // Body with the tip and the cut corner. No arcs: a zero-radius arc is dropped by some
        // renderers (Windows drew the corner uncut). The top-right corner is one quadratic curve
        // whose control point slides from the corner (rounded, unfolded) to the middle of the cut
        // (a straight diagonal, folded).
        ShapePath {
            id: bodyPath
            strokeWidth: tag.ghost ? 1 : -1
            strokeColor: tag.ghost ? tag.textColor : "transparent"
            fillColor: tag.fill
            readonly property real w: tag.width - (tag.ghost ? 0.5 : 0)
            readonly property real hh: tag.h - (tag.ghost ? 0.5 : 0)
            readonly property real o: tag.ghost ? 0.5 : 0
            readonly property real c: Math.max(tag.fold, 3)
            readonly property real k: tag.fold / tag.foldMax   // 0 rounded … 1 cut
            startX: bodyPath.hh / 2 + 1; startY: bodyPath.o
            PathLine { x: bodyPath.w - bodyPath.c; y: bodyPath.o }
            PathQuad {
                x: bodyPath.w; y: bodyPath.c
                controlX: bodyPath.w - bodyPath.k * bodyPath.c / 2
                controlY: bodyPath.o + bodyPath.k * bodyPath.c / 2
            }
            PathLine { x: bodyPath.w; y: bodyPath.hh - 3 }
            PathQuad { x: bodyPath.w - 3; y: bodyPath.hh; controlX: bodyPath.w; controlY: bodyPath.hh }
            PathLine { x: bodyPath.hh / 2 + 1; y: bodyPath.hh }
            PathQuad { x: bodyPath.hh / 2 - 1; y: bodyPath.hh - 1; controlX: bodyPath.hh / 2 - 0.2; controlY: bodyPath.hh }
            PathLine { x: 1 + bodyPath.o; y: bodyPath.hh / 2 + 1 }
            PathQuad { x: 1 + bodyPath.o; y: bodyPath.hh / 2 - 1; controlX: bodyPath.o; controlY: bodyPath.hh / 2 }
            PathLine { x: bodyPath.hh / 2 - 1; y: 1 + bodyPath.o }
            PathQuad { x: bodyPath.hh / 2 + 1; y: bodyPath.o; controlX: bodyPath.hh / 2 - 0.2; controlY: bodyPath.o }
        }
        // The fold: a darker triangle in the cut.
        ShapePath {
            id: foldPath
            strokeWidth: -1
            fillColor: tag.fold > 0.3 ? (tag.ghost ? Qt.alpha(tag.textColor, 0.45) : Qt.darker(tag.base, 1.67)) : "transparent"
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
        color: tag.textColor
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
