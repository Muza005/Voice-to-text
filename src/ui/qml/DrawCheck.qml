import QtQuick

// The tick of the canvas (path M5 12.5 l4.5 4.5 L19 7.5 in a 24 px box) drawn up to "progress":
// stroke-dashoffset in the motion kit. 0 nothing, 1 the whole tick.
Canvas {
    id: dc
    property real progress: 1
    property color color: "white"
    property real lineWidth: 2.2
    implicitWidth: 16
    implicitHeight: 16
    onProgressChanged: requestPaint()
    onColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onPaint: {
        const g = getContext("2d")
        g.reset()
        const p = Math.max(0, Math.min(1, progress))
        if (p <= 0) return
        const k = width / 24
        const pts = [[5, 12.5], [9.5, 17], [19, 7.5]]
        const l1 = Math.hypot(4.5, 4.5), l2 = Math.hypot(9.5, 9.5), len = (l1 + l2) * p
        g.lineWidth = lineWidth * k     // stroke width in the 24 px box, scaled like the path
        g.lineCap = "round"
        g.lineJoin = "round"
        g.strokeStyle = color
        g.beginPath()
        g.moveTo(pts[0][0] * k, pts[0][1] * k)
        if (len <= l1) {
            const f = len / l1
            g.lineTo((5 + 4.5 * f) * k, (12.5 + 4.5 * f) * k)
        } else {
            g.lineTo(pts[1][0] * k, pts[1][1] * k)
            const f = (len - l1) / l2
            g.lineTo((9.5 + 9.5 * f) * k, (17 - 9.5 * f) * k)
        }
        g.stroke()
    }
}
