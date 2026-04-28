import QtQuick 2.15

Canvas {
    id: chart

    property var series: []          // [{name: string, y: []}, ...]
    property var seriesColors: ["#ef4444", "#3b82f6", "#22c55e", "#f59e0b"]
    property string borderColor: "#334155"
    property string textColor: "#e2e8f0"
    property string textSecondaryColor: "#94a3b8"
    property string yLabelSuffix: "%"
    property int yLabelDecimals: 0
    property bool clampY: true
    property real yMinClamp: 0
    property real yMaxClamp: 100
    property real yPadding: 5
    property bool relativePadding: false
    property real yPaddingFactor: 0.1
    property bool skipNonPositive: false
    property real lineWidth: 2
    property int legendStep: 110
    property int legendFontSize: 11

    onSeriesChanged: chart.requestPaint()
    onSeriesColorsChanged: chart.requestPaint()
    onBorderColorChanged: chart.requestPaint()
    onTextColorChanged: chart.requestPaint()
    onTextSecondaryColorChanged: chart.requestPaint()
    onWidthChanged: chart.requestPaint()
    onHeightChanged: chart.requestPaint()
    onVisibleChanged: if (chart.visible) chart.requestPaint()

    function _computeBounds() {
        var minV = Infinity
        var maxV = -Infinity
        var n = 0
        for (var s = 0; s < series.length; s++) {
            var ys = series[s].y || []
            n = Math.max(n, ys.length)
            for (var i = 0; i < ys.length; i++) {
                var v = parseFloat(ys[i])
                if (!isNaN(v)) {
                    minV = Math.min(minV, v)
                    maxV = Math.max(maxV, v)
                }
            }
        }
        if (n < 2 || minV === Infinity) {
            return { ok: false, n: n, yMin: 0, yMax: 1 }
        }
        var span = Math.max(1, maxV - minV)
        var pad = relativePadding ? (span * yPaddingFactor) : yPadding
        minV = minV - pad
        maxV = maxV + pad
        if (clampY) {
            minV = Math.max(yMinClamp, minV)
            maxV = Math.min(yMaxClamp, maxV)
        }
        if (maxV <= minV) maxV = minV + 1
        return { ok: true, n: n, yMin: minV, yMax: maxV }
    }

    onPaint: {
        var ctx = chart.getContext("2d")
        var w = chart.width
        var h = chart.height
        ctx.clearRect(0, 0, w, h)

        if (!series || series.length === 0) return

        var pad = { l: 45, r: 12, t: 18, b: 20 }
        var pw = w - pad.l - pad.r
        var ph = h - pad.t - pad.b
        if (pw <= 10 || ph <= 10) return

        var b = _computeBounds()
        if (!b.ok) return

        var yRange = b.yMax - b.yMin

        ctx.strokeStyle = borderColor + "60"
        ctx.lineWidth = 0.5
        var gridStep = yRange > 20 ? 10 : 5
        var gStart = Math.ceil(b.yMin / gridStep) * gridStep
        for (var g = gStart; g <= b.yMax; g += gridStep) {
            var gy = pad.t + ph * (1 - (g - b.yMin) / yRange)
            ctx.beginPath()
            ctx.moveTo(pad.l, gy)
            ctx.lineTo(pad.l + pw, gy)
            ctx.stroke()
            ctx.fillStyle = textSecondaryColor
            ctx.font = "10px sans-serif"
            ctx.textAlign = "right"
            ctx.fillText(g.toFixed(yLabelDecimals) + yLabelSuffix, pad.l - 3, gy + 4)
        }
        ctx.textAlign = "start"

        for (var s = 0; s < series.length; s++) {
            var d = series[s].y || []
            if (d.length < 2) continue
            ctx.strokeStyle = seriesColors[s % seriesColors.length]
            ctx.lineWidth = lineWidth
            ctx.beginPath()
            var drawn = false
            for (var i = 0; i < d.length; i++) {
                var val = parseFloat(d[i])
                if (isNaN(val) || (skipNonPositive && val <= 0)) continue
                var x = pad.l + (i / (d.length - 1)) * pw
                var y = pad.t + ph * (1 - (val - b.yMin) / yRange)
                if (!drawn) {
                    ctx.moveTo(x, y)
                    drawn = true
                } else {
                    ctx.lineTo(x, y)
                }
            }
            ctx.stroke()
        }

        for (s = 0; s < series.length; s++) {
            ctx.fillStyle = seriesColors[s % seriesColors.length]
            ctx.fillRect(pad.l + s * legendStep, 2, 16, 3)
            ctx.fillStyle = textColor
            ctx.font = legendFontSize + "px sans-serif"
            ctx.fillText(series[s].name || ("Series " + (s + 1)), pad.l + s * legendStep + 20, 11)
        }
    }
}
