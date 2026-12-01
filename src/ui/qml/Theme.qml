pragma Singleton
import QtQuick
import VoiceToText.Core

// Colours from the design canvas (Main board palette). Theme and accent switch smoothly (SPEC 10).
QtObject {
    id: t

    // The edge panel runs in its own QML engine with a context property "look" that may override
    // the theme and the accent (SPEC 7: the panel has its own); the main window has none.
    readonly property string themeName: typeof look !== "undefined" && look && look.theme !== "app" ? look.theme : Settings.theme
    readonly property string accentName: typeof look !== "undefined" && look && look.accent !== "app" ? look.accent : Settings.accent
    readonly property bool dark: themeName === "dark"
        || (themeName === "system" && Qt.styleHints.colorScheme !== Qt.ColorScheme.Light)

    readonly property var accents: ({
        indigo: { fill: "#4f46e5", soft: "#a5a8ff" },
        coral:  { fill: "#c2410c", soft: "#ff9e78" },
        teal:   { fill: "#0f766e", soft: "#5edcc8" },
        plum:   { fill: "#9333ea", soft: "#d2a8ff" }
    })
    readonly property var acc: accents[accentName] || accents.indigo

    readonly property int fade: Motion.level === 0 ? 0 : 450

    // True while the theme or the accent is changing. Controls then skip their own colour
    // animations: chained on top of the theme's they lagged behind it (cards stayed dark).
    property bool changing: false
    onDarkChanged: { changing = true; settle.restart() }
    onAccentNameChanged: { changing = true; settle.restart() }
    property Timer settle: Timer { interval: t.fade + 80; onTriggered: t.changing = false }

    property color bg:       dark ? "#0f1115" : "#f4f3ef"
    property color surface:  dark ? "#171a20" : "#ffffff"
    property color surface2: dark ? "#1c2027" : "#f7f6f2"
    // Settings and history boards: side panel, raised fields, menus, secondary text.
    property color side:     dark ? "#12141a" : "#ebe9e3"
    property color surface3: dark ? "#1f232b" : "#efede7"
    property color menu:     dark ? "#20242c" : "#ffffff"
    property color text2:    dark ? "#c9ced6" : "#3c3b37"
    property color border:   dark ? "#2a2f38" : "#e2dfd8"
    property color border2:  dark ? "#3a404b" : "#d3cfc6"
    property color text:     dark ? "#eceef2" : "#18181b"
    property color muted:    dark ? "#9aa1ad" : "#5f6168"
    property color accent:   acc.fill
    property color accentText: dark ? acc.soft : acc.fill
    property color tint:     Qt.alpha(acc.fill, dark ? 0.2 : 0.1)
    property color track:    dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)
    property color danger:   dark ? "#f87171" : "#dc2626"
    property color warning:  dark ? "#fbbf24" : "#b45309"

    Behavior on bg { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on surface { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on surface2 { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on side { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on surface3 { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on border { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on border2 { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on text { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on muted { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on accent { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on accentText { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on tint { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }
    Behavior on track { ColorAnimation { duration: t.fade; easing.type: Easing.InOutQuad } }

    readonly property int radius: 14
}
