import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Dialogs

Item {
    id: chart

    property string chartKey: ""
    property string title: ""
    property string yLabel: ""
    property string graphType: "line"
    property var series: []
    property var markers: []
    property string markerColor: "#f59e0b"
    property var colors: ({})
    property bool showTimeAxis: false

    // Periodos de análisis seleccionados (array de {start, end})
    property var analysisPeriods: []
    property real zoomXMin: NaN
    property real zoomXMax: NaN
    property real zoomYMin: NaN
    property real zoomYMax: NaN

    // Visual toggles (controlled from the context menu)
    property bool showCrosshair: true
    property bool snapCrosshair: true
    property bool showLegend: true
    property string legendPos: "tl"   // tl | tr | bl | br
    property var hiddenSeries: []    // indices of series hidden from rendering

    function toggleSeriesVisible(idx) {
        var h = chart.hiddenSeries ? chart.hiddenSeries.slice() : []
        var k = h.indexOf(idx)
        if (k === -1) h.push(idx)
        else h.splice(k, 1)
        chart.hiddenSeries = h
        _syncData()
        _initRange()
        reload()
    }

    // ── Thresholds (movable lines + legend of crossings) ──
    property bool showThresholdY: false
    property bool showThresholdX: false
    property real thresholdY: NaN    // in data Y-units
    property real thresholdX: NaN    // in data X-units
    property color thresholdColor: "#f97316"

    // ── Region of interest (two draggable vertical bounds for stats) ──
    property bool showRoi: false
    property real roiXMin: NaN
    property real roiXMax: NaN
    property color roiColor: "#22d3ee"

    // ── Draw mode & gap detection (line breaks on time gaps) ──
    property string drawMode: "auto"   // auto | line | points | both
    property real gapThreshold: 0      // seconds; 0 disables. Only with showTimeAxis.

    // Snapshot of the full data extent (captured on _initRange), so that time-
    // range presets can reset without relying on the zoom state.
    property real dataXMin: NaN
    property real dataXMax: NaN

    function _ensureRoiInit() {
        if (isNaN(chart.zoomXMin)) return
        if (isNaN(chart.roiXMin) || isNaN(chart.roiXMax)) {
            var r = chart.zoomXMax - chart.zoomXMin
            chart.roiXMin = chart.zoomXMin + r * 0.25
            chart.roiXMax = chart.zoomXMin + r * 0.75
        }
    }

    function _ensureThresholdsInit() {
        if (isNaN(chart.zoomXMin) || isNaN(chart.zoomYMin)) return
        if (isNaN(chart.thresholdY))
            chart.thresholdY = (chart.zoomYMin + chart.zoomYMax) / 2.0
        if (isNaN(chart.thresholdX))
            chart.thresholdX = (chart.zoomXMin + chart.zoomXMax) / 2.0
    }

    function _fmtX(xv) {
        if (isNaN(xv)) return "—"
        if (chart.showTimeAxis) {
            var d = new Date(xv * 1000)
            if (!isNaN(d.getTime()))
                return Qt.formatDateTime(d, "dd/MM hh:mm:ss")
        }
        return Number(xv).toFixed(2)
    }
    function _fmtY(yv) {
        if (isNaN(yv)) return "—"
        return Number(yv).toFixed(3)
    }

    // Compute crossings of Y threshold across all series (linear interp).
    function _crossingsY(thY) {
        var out = []
        if (!chart.series || isNaN(thY)) return out
        for (var s = 0; s < chart.series.length; s++) {
            var sx = chart.series[s].x || []
            var sy = chart.series[s].y || []
            var nm = chart.series[s].name || ("S" + (s + 1))
            for (var i = 1; i < sy.length; i++) {
                var y0 = Number(sy[i - 1]), y1 = Number(sy[i])
                if (isNaN(y0) || isNaN(y1)) continue
                var crosses = (y0 <= thY && y1 >= thY) || (y0 >= thY && y1 <= thY)
                if (!crosses || y0 === y1) continue
                var t = (thY - y0) / (y1 - y0)
                var x0 = Number(sx[i - 1]), x1 = Number(sx[i])
                var xi = x0 + t * (x1 - x0)
                out.push({ name: nm, x: xi, y: thY })
            }
        }
        return out
    }

    // Value of each series interpolated AT threshold X (single point per series).
    function _crossingsX(thX) {
        var out = []
        if (!chart.series || isNaN(thX)) return out
        for (var s = 0; s < chart.series.length; s++) {
            var sx = chart.series[s].x || []
            var sy = chart.series[s].y || []
            var nm = chart.series[s].name || ("S" + (s + 1))
            if (sx.length < 2) continue
            // find bracketing pair
            var hit = false
            for (var i = 1; i < sx.length; i++) {
                var x0 = Number(sx[i - 1]), x1 = Number(sx[i])
                if ((x0 <= thX && thX <= x1) || (x1 <= thX && thX <= x0)) {
                    var y0 = Number(sy[i - 1]), y1 = Number(sy[i])
                    var tt = (x1 === x0) ? 0 : (thX - x0) / (x1 - x0)
                    var yi = y0 + tt * (y1 - y0)
                    out.push({ name: nm, x: thX, y: yi })
                    hit = true
                    break
                }
            }
            if (!hit) {
                // threshold outside series X range → skip
            }
        }
        return out
    }

    // Helper that builds the same icon URL used in Main.qml (image://icons/{name}/{color}/{size})
    function _icon(name, color, size) {
        var c = String(color || "#e2e8f0").replace("#", "")
        return "image://icons/" + name + "/" + c + "/" + (size || 14)
    }

    function _autoRangeY() {
        if (!bmsGraphProvider) return
        var r = bmsGraphProvider.getDataRange(_safeKey())
        if (r === "") return
        var obj = JSON.parse(r)
        zoomYMin = obj.ymin
        zoomYMax = obj.ymax
        reload()
    }

    function _isEmpty() {
        return !series || series.length === 0
    }

    function _safeKey() {
        if (!chartKey || chartKey === "") return "bms_default"
        return chartKey.replace(/[^a-zA-Z0-9_\-]/g, "_")
    }

    function _syncData() {
        if (!bmsGraphProvider) return
        var src = series || []
        var hidden = chart.hiddenSeries || []
        var filtered = []
        for (var i = 0; i < src.length; i++) {
            if (hidden.indexOf(i) === -1) filtered.push(src[i])
        }
        var payload = {
            "series": filtered,
            "markers": markers || [],
            "markerColor": markerColor
        }
        bmsGraphProvider.setGraphData(_safeKey(), JSON.stringify(payload))
    }

    // Estimate a reasonable "gap" threshold: 5 × median(Δx) over the first
    // visible series. Returns 0 if there is not enough data.
    function _autoGapThreshold() {
        var src = chart.series || []
        var hidden = chart.hiddenSeries || []
        for (var i = 0; i < src.length; i++) {
            if (hidden.indexOf(i) !== -1) continue
            var s = src[i]
            var xs = s && s.ts ? s.ts : (s && s.x ? s.x : null)
            if (!xs || xs.length < 3) continue
            var diffs = []
            for (var k = 1; k < xs.length; k++) {
                var d = Number(xs[k]) - Number(xs[k - 1])
                if (d > 0) diffs.push(d)
            }
            if (diffs.length === 0) continue
            diffs.sort(function(a, b) { return a - b })
            var med = diffs[Math.floor(diffs.length / 2)]
            return med * 5
        }
        return 0
    }

    function _initRange() {
        if (!bmsGraphProvider) return
        var r = bmsGraphProvider.getDataRange(_safeKey())
        if (r === "") {
            zoomXMin = NaN
            zoomXMax = NaN
            zoomYMin = NaN
            zoomYMax = NaN
            dataXMin = NaN
            dataXMax = NaN
            return
        }
        var obj = JSON.parse(r)
        zoomXMin = obj.xmin
        zoomXMax = obj.xmax
        zoomYMin = obj.ymin
        zoomYMax = obj.ymax
        dataXMin = obj.xmin
        dataXMax = obj.xmax
    }

    // Apply a time range (in the same units as X axis). If min/max are NaN or
    // invalid, resets the X zoom to the full data extent.
    function applyTimeRange(xMin, xMax) {
        if (isNaN(xMin) || isNaN(xMax) || xMin >= xMax) {
            if (!isNaN(dataXMin) && !isNaN(dataXMax)) {
                zoomXMin = dataXMin
                zoomXMax = dataXMax
            }
        } else {
            if (!isNaN(dataXMin) && xMin < dataXMin) xMin = dataXMin
            if (!isNaN(dataXMax) && xMax > dataXMax) xMax = dataXMax
            zoomXMin = xMin
            zoomXMax = xMax
        }
        reload()
    }

    function reload() {
        graphImg.cacheBust += 1
        graphImg.source = graphImg.buildSource()
    }

    onSeriesChanged: {
        _syncData()
        _initRange()
        reload()
    }

    onMarkersChanged: {
        _syncData()
        reload()
    }

    function _syncPeriods() {
        if (!bmsGraphProvider || !bmsGraphProvider.setAnalysisPeriods) return
        var p = chart.analysisPeriods || []
        bmsGraphProvider.setAnalysisPeriods(_safeKey(), JSON.stringify(p))
    }

    onAnalysisPeriodsChanged: {
        _syncPeriods()
        reload()
    }

    Component.onCompleted: {
        _syncData()
        _syncPeriods()
        _initRange()
        reload()
    }

    Image {
        id: graphImg
        anchors.fill: parent
        anchors.margins: 2
        fillMode: Image.Stretch
        cache: false
        sourceSize.width: Math.max(200, Math.round(width))
        sourceSize.height: Math.max(150, Math.round(height))
        property int cacheBust: 0

        // Re-render at new resolution when the container resizes so pyqtgraph
        // draws axes/labels proportional to the actual pixel dimensions.
        onWidthChanged: Qt.callLater(chart.reload)
        onHeightChanged: Qt.callLater(chart.reload)

        property real plotLeft: 0.10
        property real plotRight: 0.95
        property real plotTop: 0.08
        property real plotBottom: 0.88

        onStatusChanged: {
            if (status === Image.Ready && bmsGraphProvider) {
                var m = bmsGraphProvider.getPlotMargins(chart._safeKey())
                if (m !== "") {
                    var mg = JSON.parse(m)
                    plotLeft = mg.left
                    plotRight = mg.right
                    plotTop = mg.top
                    plotBottom = mg.bottom
                }
            }
        }

        function buildSource() {
            var bg = (chart.colors.graphBg || "#0f172a").replace("#", "")
            var grid = (chart.colors.graphGrid || "#1e293b").replace("#", "")
            var line = (chart.colors.accent || "#06b6d4").replace("#", "")
            var txt = (chart.colors.text || "#e2e8f0").replace("#", "")
            var t = (chart.title || "").replace(/ /g, "_")
            var zoom = "none"
            if (!isNaN(chart.zoomXMin)) {
                zoom = chart.zoomXMin + "," + chart.zoomXMax + "," + chart.zoomYMin + "," + chart.zoomYMax
            }
            var xl = chart.showTimeAxis ? "Tiempo" : "Muestra"
            var yl = (chart.yLabel || "").replace(/ /g, "_")
            var gt = chart.graphType || "line"
            var tax = chart.showTimeAxis ? "time" : "idx"
            var leg = chart.showLegend ? "leg" : "noleg"
            var lpos = chart.legendPos || "tl"
            var dmode = chart.drawMode || "auto"
            // Gap detection only applies when using the time axis. Encoded as
            // a plain number (seconds). 0 disables.
            var gap = (chart.showTimeAxis && chart.gapThreshold > 0) ? chart.gapThreshold : 0
            return "image://bmsgraphs/" + chart._safeKey() + "/" + bg + "/" + grid + "/" + line + "/" + txt + "/" + t + "/" + gt + "/" + zoom + "/" + xl + "/" + yl + "/" + cacheBust + "/" + tax + "/" + leg + "/" + lpos + "/" + dmode + "/" + gap
        }
    }

    MouseArea {
        id: ma
        anchors.fill: graphImg
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

        property bool panning: false
        property real panLastX: 0
        property real panLastY: 0

        property bool tooltipVisible: false
        property real tooltipX: 0
        property real tooltipY: 0
        property string tooltipText: ""

        property real imgOffX: (graphImg.width - graphImg.paintedWidth) / 2
        property real imgOffY: (graphImg.height - graphImg.paintedHeight) / 2

        // Plot-area pixel bounds (for crosshair lines)
        property real plotPxLeft:   imgOffX + graphImg.plotLeft   * (graphImg.paintedWidth  || graphImg.width)
        property real plotPxRight:  imgOffX + graphImg.plotRight  * (graphImg.paintedWidth  || graphImg.width)
        property real plotPxTop:    imgOffY + graphImg.plotTop    * (graphImg.paintedHeight || graphImg.height)
        property real plotPxBottom: imgOffY + graphImg.plotBottom * (graphImg.paintedHeight || graphImg.height)

        onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton) {
                contextMenu.popup()
            }
        }

        onWheel: function(wheel) {
            if (isNaN(chart.zoomXMin)) return

            var factor = wheel.angleDelta.y > 0 ? 0.8 : 1.25
            var xRange = chart.zoomXMax - chart.zoomXMin
            var yRange = chart.zoomYMax - chart.zoomYMin

            var pw = graphImg.paintedWidth || 1
            var ph = graphImg.paintedHeight || 1
            var normX = (mouseX - imgOffX) / pw
            var normY = (mouseY - imgOffY) / ph
            var plotNormX = (normX - graphImg.plotLeft) / (graphImg.plotRight - graphImg.plotLeft)
            var plotNormY = (normY - graphImg.plotTop) / (graphImg.plotBottom - graphImg.plotTop)
            plotNormX = Math.max(0, Math.min(1, plotNormX))
            plotNormY = Math.max(0, Math.min(1, plotNormY))

            var centerX = chart.zoomXMin + plotNormX * xRange
            var centerY = chart.zoomYMax - plotNormY * yRange

            var newXRange = xRange * factor
            var newYRange = yRange * factor

            chart.zoomXMin = centerX - plotNormX * newXRange
            chart.zoomXMax = centerX + (1 - plotNormX) * newXRange
            chart.zoomYMin = centerY - (1 - plotNormY) * newYRange
            chart.zoomYMax = centerY + plotNormY * newYRange
            chart.reload()
        }

        onPressed: function(mouse) {
            if (mouse.button === Qt.MiddleButton) {
                panning = true
                panLastX = mouse.x
                panLastY = mouse.y
                cursorShape = Qt.ClosedHandCursor
            }
        }

        onReleased: function(mouse) {
            if (mouse.button === Qt.MiddleButton) {
                panning = false
                cursorShape = Qt.ArrowCursor
            }
        }

        onDoubleClicked: {
            chart._initRange()
            chart.reload()
        }

        onPositionChanged: function(mouse) {
            if (panning && !isNaN(chart.zoomXMin)) {
                var dx = mouse.x - panLastX
                var dy = mouse.y - panLastY
                panLastX = mouse.x
                panLastY = mouse.y

                var plotW = (graphImg.plotRight - graphImg.plotLeft) * (graphImg.paintedWidth || 1)
                var plotH = (graphImg.plotBottom - graphImg.plotTop) * (graphImg.paintedHeight || 1)
                if (plotW <= 0 || plotH <= 0) return

                var xr = chart.zoomXMax - chart.zoomXMin
                var yr = chart.zoomYMax - chart.zoomYMin
                chart.zoomXMin += -(dx / plotW) * xr
                chart.zoomXMax += -(dx / plotW) * xr
                chart.zoomYMin += (dy / plotH) * yr
                chart.zoomYMax += (dy / plotH) * yr
                chart.reload()
                tooltipVisible = false
                return
            }

            if (chart._isEmpty() || !bmsGraphProvider || isNaN(chart.zoomXMin)) {
                tooltipVisible = false
                return
            }

            var pw = graphImg.paintedWidth || 1
            var ph = graphImg.paintedHeight || 1
            var normX = (mouse.x - imgOffX) / pw
            var normY = (mouse.y - imgOffY) / ph
            if (normX < graphImg.plotLeft || normX > graphImg.plotRight ||
                normY < graphImg.plotTop || normY > graphImg.plotBottom) {
                tooltipVisible = false
                return
            }

            var plotNormX = (normX - graphImg.plotLeft) / (graphImg.plotRight - graphImg.plotLeft)
            var plotNormY = (normY - graphImg.plotTop) / (graphImg.plotBottom - graphImg.plotTop)
            var result = bmsGraphProvider.getNearestPoint(
                chart._safeKey(), plotNormX, plotNormY,
                chart.zoomXMin, chart.zoomXMax,
                chart.zoomYMin, chart.zoomYMax
            )
            if (result === "") {
                tooltipVisible = false
                return
            }

            var pt = JSON.parse(result)
            var screenFracX = graphImg.plotLeft + pt.px * (graphImg.plotRight - graphImg.plotLeft)
            var screenFracY = graphImg.plotTop + pt.py * (graphImg.plotBottom - graphImg.plotTop)
            tooltipX = imgOffX + screenFracX * pw
            tooltipY = imgOffY + screenFracY * ph
            tooltipText = (pt.name && pt.name !== "" ? (pt.name + "\n") : "") + "X: " + pt.x + "\nY: " + pt.y
            tooltipVisible = true
        }

        onExited: {
            tooltipVisible = false
            if (panning) {
                panning = false
                cursorShape = Qt.ArrowCursor
            }
        }
    }

    Rectangle {
        visible: ma.tooltipVisible
        x: Math.max(6, Math.min(parent.width - width - 6, ma.tooltipX + 10))
        y: Math.max(6, Math.min(parent.height - height - 6, ma.tooltipY - height - 6))
        width: tooltipTextItem.paintedWidth + 12
        height: tooltipTextItem.paintedHeight + 10
        radius: 6
        color: "#0f172acc"
        border.color: chart.colors.border || "#334155"
        z: 10

        Text {
            id: tooltipTextItem
            anchors.centerIn: parent
            text: ma.tooltipText
            color: chart.colors.text || "#e2e8f0"
            font.pixelSize: 11
        }
    }

    // Crosshair — vertical line through hovered point
    Rectangle {
        visible: chart.showCrosshair && ma.tooltipVisible
        x: ma.tooltipX
        y: ma.plotPxTop
        width: 1
        height: Math.max(0, ma.plotPxBottom - ma.plotPxTop)
        color: (chart.colors.accent || "#06b6d4") + "99"
        z: 9
    }
    // Crosshair — horizontal line through hovered point
    Rectangle {
        visible: chart.showCrosshair && ma.tooltipVisible
        x: ma.plotPxLeft
        y: ma.tooltipY
        width: Math.max(0, ma.plotPxRight - ma.plotPxLeft)
        height: 1
        color: (chart.colors.accent || "#06b6d4") + "99"
        z: 9
    }

    // ─────────────────────────────────────────────
    //  Threshold lines (movable) + crossings legend
    // ─────────────────────────────────────────────
    QtObject {
        id: thr
        property real plotW: Math.max(1, ma.plotPxRight - ma.plotPxLeft)
        property real plotH: Math.max(1, ma.plotPxBottom - ma.plotPxTop)
        property real xRange: (chart.zoomXMax - chart.zoomXMin) || 1
        property real yRange: (chart.zoomYMax - chart.zoomYMin) || 1

        function yToPx(yv) {
            return ma.plotPxTop + (1 - (yv - chart.zoomYMin) / yRange) * plotH
        }
        function xToPx(xv) {
            return ma.plotPxLeft + ((xv - chart.zoomXMin) / xRange) * plotW
        }
        function pxToY(py) {
            return chart.zoomYMin + (1 - (py - ma.plotPxTop) / plotH) * yRange
        }
        function pxToX(px) {
            return chart.zoomXMin + ((px - ma.plotPxLeft) / plotW) * xRange
        }
    }

    // Horizontal threshold line (Y) ───────────────────────────────
    Item {
        id: thrYLayer
        visible: chart.showThresholdY && !isNaN(chart.thresholdY) && !isNaN(chart.zoomYMin)
        anchors.fill: parent
        z: 11

        Rectangle {
            id: thrYLine
            x: ma.plotPxLeft
            y: thr.yToPx(chart.thresholdY) - 1
            width: thr.plotW
            height: 2
            color: chart.thresholdColor
            opacity: 0.85
        }
        // Drag handle on the right edge
        Rectangle {
            id: thrYHandle
            width: 14; height: 14; radius: 7
            x: ma.plotPxRight - width - 2
            y: thrYLine.y - (height - thrYLine.height) / 2
            color: chart.thresholdColor
            border.color: "#ffffff"; border.width: 1
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.SizeVerCursor
                drag.target: thrYHandle
                drag.axis: Drag.YAxis
                drag.minimumY: ma.plotPxTop - parent.height / 2
                drag.maximumY: ma.plotPxBottom - parent.height / 2
                onPositionChanged: {
                    if (drag.active) {
                        var cy = thrYHandle.y + thrYHandle.height / 2
                        chart.thresholdY = thr.pxToY(cy)
                    }
                }
            }
        }
        // Value label at the left edge of the line
        Rectangle {
            x: ma.plotPxLeft + 4
            y: thrYLine.y - 11
            width: thrYVal.paintedWidth + 8
            height: thrYVal.paintedHeight + 4
            radius: 4
            color: chart.thresholdColor + "cc"
            Text {
                id: thrYVal
                anchors.centerIn: parent
                text: "Y = " + chart._fmtY(chart.thresholdY)
                color: "#0b1220"
                font.pixelSize: 10; font.bold: true
            }
        }
    }

    // Vertical threshold line (X) ─────────────────────────────────
    Item {
        id: thrXLayer
        visible: chart.showThresholdX && !isNaN(chart.thresholdX) && !isNaN(chart.zoomXMin)
        anchors.fill: parent
        z: 11

        Rectangle {
            id: thrXLine
            x: thr.xToPx(chart.thresholdX) - 1
            y: ma.plotPxTop
            width: 2
            height: thr.plotH
            color: chart.thresholdColor
            opacity: 0.85
        }
        Rectangle {
            id: thrXHandle
            width: 14; height: 14; radius: 7
            x: thrXLine.x - (width - thrXLine.width) / 2
            y: ma.plotPxTop + 2
            color: chart.thresholdColor
            border.color: "#ffffff"; border.width: 1
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.SizeHorCursor
                drag.target: thrXHandle
                drag.axis: Drag.XAxis
                drag.minimumX: ma.plotPxLeft - parent.width / 2
                drag.maximumX: ma.plotPxRight - parent.width / 2
                onPositionChanged: {
                    if (drag.active) {
                        var cx = thrXHandle.x + thrXHandle.width / 2
                        chart.thresholdX = thr.pxToX(cx)
                    }
                }
            }
        }
        // Value label at the top of the line
        Rectangle {
            x: Math.min(ma.plotPxRight - width - 2, Math.max(ma.plotPxLeft + 2, thrXLine.x + 6))
            y: ma.plotPxTop + 20
            width: thrXVal.paintedWidth + 8
            height: thrXVal.paintedHeight + 4
            radius: 4
            color: chart.thresholdColor + "cc"
            Text {
                id: thrXVal
                anchors.centerIn: parent
                text: "X = " + chart._fmtX(chart.thresholdX)
                color: "#0b1220"
                font.pixelSize: 10; font.bold: true
            }
        }
    }

    // ─────────────────────────────────────────────
    //  ROI (Region of interest) — 2 vertical bounds
    // ─────────────────────────────────────────────
    Item {
        id: roiLayer
        visible: chart.showRoi && !isNaN(chart.roiXMin) && !isNaN(chart.roiXMax) && !isNaN(chart.zoomXMin)
        anchors.fill: parent
        z: 10

        Rectangle {
            id: roiBand
            x: Math.min(thr.xToPx(chart.roiXMin), thr.xToPx(chart.roiXMax))
            y: ma.plotPxTop
            width: Math.abs(thr.xToPx(chart.roiXMax) - thr.xToPx(chart.roiXMin))
            height: thr.plotH
            color: String(chart.roiColor) + "22"
            border.color: "transparent"
        }
        Rectangle {
            id: roiLineA
            x: thr.xToPx(chart.roiXMin) - 1
            y: ma.plotPxTop
            width: 2; height: thr.plotH
            color: chart.roiColor
            opacity: 0.9
        }
        Rectangle {
            id: roiLineB
            x: thr.xToPx(chart.roiXMax) - 1
            y: ma.plotPxTop
            width: 2; height: thr.plotH
            color: chart.roiColor
            opacity: 0.9
        }
        Rectangle {
            id: roiHandleA
            width: 14; height: 14; radius: 3
            x: roiLineA.x - (width - roiLineA.width) / 2
            y: ma.plotPxBottom - height - 2
            color: chart.roiColor
            border.color: "#ffffff"; border.width: 1
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.SizeHorCursor
                drag.target: roiHandleA
                drag.axis: Drag.XAxis
                drag.minimumX: ma.plotPxLeft - parent.width / 2
                drag.maximumX: ma.plotPxRight - parent.width / 2
                onPositionChanged: {
                    if (drag.active) {
                        var cx = roiHandleA.x + roiHandleA.width / 2
                        chart.roiXMin = thr.pxToX(cx)
                    }
                }
            }
        }
        Rectangle {
            id: roiHandleB
            width: 14; height: 14; radius: 3
            x: roiLineB.x - (width - roiLineB.width) / 2
            y: ma.plotPxBottom - height - 2
            color: chart.roiColor
            border.color: "#ffffff"; border.width: 1
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.SizeHorCursor
                drag.target: roiHandleB
                drag.axis: Drag.XAxis
                drag.minimumX: ma.plotPxLeft - parent.width / 2
                drag.maximumX: ma.plotPxRight - parent.width / 2
                onPositionChanged: {
                    if (drag.active) {
                        var cx = roiHandleB.x + roiHandleB.width / 2
                        chart.roiXMax = thr.pxToX(cx)
                    }
                }
            }
        }
        // Small labels near each bound
        Rectangle {
            x: roiLineA.x + 4
            y: ma.plotPxTop + 4
            width: roiALbl.paintedWidth + 8; height: roiALbl.paintedHeight + 4
            radius: 3
            color: String(chart.roiColor) + "cc"
            Text {
                id: roiALbl; anchors.centerIn: parent
                text: "A: " + chart._fmtX(chart.roiXMin)
                color: "#0b1220"; font.pixelSize: 10; font.bold: true
            }
        }
        Rectangle {
            x: Math.max(ma.plotPxLeft + 2, roiLineB.x - roiBLbl.paintedWidth - 12)
            y: ma.plotPxTop + 4
            width: roiBLbl.paintedWidth + 8; height: roiBLbl.paintedHeight + 4
            radius: 3
            color: String(chart.roiColor) + "cc"
            Text {
                id: roiBLbl; anchors.centerIn: parent
                text: "B: " + chart._fmtX(chart.roiXMax)
                color: "#0b1220"; font.pixelSize: 10; font.bold: true
            }
        }
    }

    // Crossings legend (auto-adjusts to current thresholds) ───────
    Rectangle {
        id: thrLegend
        visible: chart.showThresholdY || chart.showThresholdX
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 8
        anchors.rightMargin: 8
        width: Math.min(parent.width - 16, thrLegendText.implicitWidth + 18)
        height: thrLegendText.implicitHeight + 12
        radius: 6
        color: (chart.colors.surface || "#0f172a") + "e6"
        border.color: chart.thresholdColor
        border.width: 1
        z: 12

        Text {
            id: thrLegendText
            anchors.centerIn: parent
            color: chart.colors.text || "#e2e8f0"
            font.pixelSize: 10
            font.family: "Consolas, Menlo, monospace"
            textFormat: Text.PlainText
            text: {
                var lines = []
                if (chart.showThresholdY && !isNaN(chart.thresholdY)) {
                    lines.push("▬ Y = " + chart._fmtY(chart.thresholdY) + "  (cruces)")
                    var cy = chart._crossingsY(chart.thresholdY)
                    if (cy.length === 0) {
                        lines.push("   · ninguno")
                    } else {
                        var maxN = Math.min(cy.length, 6)
                        for (var i = 0; i < maxN; i++) {
                            lines.push("   · " + cy[i].name + " @ X=" + chart._fmtX(cy[i].x))
                        }
                        if (cy.length > maxN)
                            lines.push("   … (+" + (cy.length - maxN) + " más)")
                    }
                }
                if (chart.showThresholdX && !isNaN(chart.thresholdX)) {
                    if (lines.length > 0) lines.push("")
                    lines.push("▮ X = " + chart._fmtX(chart.thresholdX) + "  (Y en serie)")
                    var cx = chart._crossingsX(chart.thresholdX)
                    if (cx.length === 0) {
                        lines.push("   · fuera de rango")
                    } else {
                        var maxM = Math.min(cx.length, 6)
                        for (var j = 0; j < maxM; j++) {
                            lines.push("   · " + cx[j].name + " → Y=" + chart._fmtY(cx[j].y))
                        }
                        if (cx.length > maxM)
                            lines.push("   … (+" + (cx.length - maxM) + " más)")
                    }
                }
                return lines.join("\n")
            }
        }
    }

    // ── Right-click context menu (styled like 1553 panel menu, with FA icons) ──
    component BmsMenuItem: MenuItem {
        id: bmi
        property string iconName: ""
        property color iconColor: chart.colors.text || "#e2e8f0"
        implicitHeight: 34
        background: Rectangle {
            color: bmi.highlighted ? (chart.colors.hover || "#334155") : "transparent"
            radius: 6
        }
        contentItem: Row {
            spacing: 10
            leftPadding: 10
            rightPadding: 12
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            Image {
                width: 18; height: 18
                anchors.verticalCenter: parent.verticalCenter
                fillMode: Image.PreserveAspectFit
                smooth: true
                source: bmi.iconName === "" ? "" : chart._icon(bmi.iconName, bmi.iconColor, 18)
                visible: bmi.iconName !== ""
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: bmi.text
                color: bmi.enabled ? (chart.colors.text || "#e2e8f0") : "#64748b"
                font.pixelSize: 13
            }
        }
    }

    Menu {
        id: contextMenu

        background: Rectangle {
            implicitWidth: 260
            color: chart.colors.surface || "#0f172a"
            radius: 10
            border.color: chart.colors.border || "#334155"
            border.width: 1
        }

        // ── View ──
        BmsMenuItem {
            text: "Ver todo"
            iconName: "fa5s.expand"
            onTriggered: { chart._initRange(); chart.reload() }
        }
        BmsMenuItem {
            text: "Auto-ajustar Y"
            iconName: "fa5s.arrows-alt-v"
            onTriggered: chart._autoRangeY()
        }

        MenuSeparator { contentItem: Rectangle { implicitHeight: 1; color: chart.colors.border || "#334155" } }

        // ── Display toggles ──
        BmsMenuItem {
            text: chart.showCrosshair ? "Ocultar cruceta" : "Mostrar cruceta"
            iconName: "fa5s.crosshairs"
            onTriggered: chart.showCrosshair = !chart.showCrosshair
        }
        BmsMenuItem {
            text: chart.snapCrosshair ? "Puntero libre" : "Seguir gráfica"
            iconName: "fa5s.magnet"
            enabled: chart.showCrosshair
            onTriggered: chart.snapCrosshair = !chart.snapCrosshair
        }
        BmsMenuItem {
            text: chart.showLegend ? "Ocultar leyenda" : "Mostrar leyenda"
            iconName: "fa5s.list-ul"
            onTriggered: { chart.showLegend = !chart.showLegend; chart.reload() }
        }
        BmsMenuItem {
            text: (chart.legendPos === "tl" ? "✓  " : "    ") + "Leyenda ↖ sup. izquierda"
            iconName: "fa5s.arrow-up"
            enabled: chart.showLegend
            onTriggered: { chart.legendPos = "tl"; chart.reload() }
        }
        BmsMenuItem {
            text: (chart.legendPos === "tr" ? "✓  " : "    ") + "Leyenda ↗ sup. derecha"
            iconName: "fa5s.arrow-up"
            enabled: chart.showLegend
            onTriggered: { chart.legendPos = "tr"; chart.reload() }
        }
        BmsMenuItem {
            text: (chart.legendPos === "bl" ? "✓  " : "    ") + "Leyenda ↙ inf. izquierda"
            iconName: "fa5s.arrow-down"
            enabled: chart.showLegend
            onTriggered: { chart.legendPos = "bl"; chart.reload() }
        }
        BmsMenuItem {
            text: (chart.legendPos === "br" ? "✓  " : "    ") + "Leyenda ↘ inf. derecha"
            iconName: "fa5s.arrow-down"
            enabled: chart.showLegend
            onTriggered: { chart.legendPos = "br"; chart.reload() }
        }
        BmsMenuItem {
            text: "Series visibles…"
            iconName: "fa5s.eye"
            enabled: (chart.series || []).length > 0
            onTriggered: seriesPanel.open()
        }
        BmsMenuItem {
            text: chart.showTimeAxis ? "Eje X → Muestra" : "Eje X → Tiempo"
            iconName: "fa5s.clock"
            onTriggered: { chart.showTimeAxis = !chart.showTimeAxis; chart.reload() }
        }

        MenuSeparator { contentItem: Rectangle { implicitHeight: 1; color: chart.colors.border || "#334155" } }

        // ── Draw mode (line / points / both) ──
        BmsMenuItem {
            text: (chart.drawMode === "line"   ? "✓  " : "    ") + "Trazo: línea"
            iconName: "fa5s.minus"
            onTriggered: { chart.drawMode = "line"; chart.reload() }
        }
        BmsMenuItem {
            text: (chart.drawMode === "points" ? "✓  " : "    ") + "Trazo: puntos"
            iconName: "fa5s.braille"
            onTriggered: { chart.drawMode = "points"; chart.reload() }
        }
        BmsMenuItem {
            text: (chart.drawMode === "both"   ? "✓  " : "    ") + "Trazo: línea + puntos"
            iconName: "fa5s.grip-lines"
            onTriggered: { chart.drawMode = "both"; chart.reload() }
        }

        // ── Gap detection ──
        BmsMenuItem {
            text: (chart.gapThreshold > 0 ? "✓  " : "    ") + "Detectar paradas (cortar líneas)"
            iconName: "fa5s.unlink"
            enabled: chart.showTimeAxis
            onTriggered: {
                if (chart.gapThreshold > 0) {
                    chart.gapThreshold = 0
                } else {
                    // Auto: 5× la mediana del Δt entre muestras de la 1.ª serie visible
                    chart.gapThreshold = chart._autoGapThreshold()
                    if (chart.gapThreshold <= 0) chart.gapThreshold = 60 // fallback: 1 min
                }
                chart.reload()
            }
        }

        MenuSeparator { contentItem: Rectangle { implicitHeight: 1; color: chart.colors.border || "#334155" } }

        // ── Time-range presets (only meaningful with time axis) ──
        BmsMenuItem {
            text: "Rango: todo"
            iconName: "fa5s.expand-arrows-alt"
            onTriggered: chart.applyTimeRange(NaN, NaN)
        }
        BmsMenuItem {
            text: "Rango: última hora"
            iconName: "fa5s.hourglass-half"
            enabled: chart.showTimeAxis && !isNaN(chart.dataXMax)
            onTriggered: chart.applyTimeRange(chart.dataXMax - 3600, chart.dataXMax)
        }
        BmsMenuItem {
            text: "Rango: últimas 24 h"
            iconName: "fa5s.calendar-day"
            enabled: chart.showTimeAxis && !isNaN(chart.dataXMax)
            onTriggered: chart.applyTimeRange(chart.dataXMax - 86400, chart.dataXMax)
        }
        BmsMenuItem {
            text: "Rango: últimos 7 días"
            iconName: "fa5s.calendar-week"
            enabled: chart.showTimeAxis && !isNaN(chart.dataXMax)
            onTriggered: chart.applyTimeRange(chart.dataXMax - 7 * 86400, chart.dataXMax)
        }
        BmsMenuItem {
            text: "Rango personalizado…"
            iconName: "fa5s.sliders-h"
            onTriggered: timeRangeDialog.openForChart()
        }
        BmsMenuItem {
            text: "Mostrar estadísticas"
            iconName: "fa5s.chart-bar"
            onTriggered: {
                if (!bmsGraphProvider) return
                var txt
                if (chart.showRoi && !isNaN(chart.roiXMin) && !isNaN(chart.roiXMax)) {
                    txt = bmsGraphProvider.getSeriesStatsRange(
                        chart._safeKey(), chart.roiXMin, chart.roiXMax)
                } else {
                    txt = bmsGraphProvider.getSeriesStats(chart._safeKey())
                }
                statsDialogBody.text = txt
                statsDialog.open()
            }
        }

        MenuSeparator { contentItem: Rectangle { implicitHeight: 1; color: chart.colors.border || "#334155" } }

        // ── Region of interest (for statistics) ──
        BmsMenuItem {
            text: chart.showRoi ? "Ocultar zona de interés" : "Mostrar zona de interés"
            iconName: "fa5s.arrows-alt-h"
            iconColor: chart.roiColor
            onTriggered: {
                chart._ensureRoiInit()
                chart.showRoi = !chart.showRoi
            }
        }
        BmsMenuItem {
            text: "Centrar zona de interés"
            iconName: "fa5s.compress-arrows-alt"
            iconColor: chart.roiColor
            enabled: chart.showRoi
            onTriggered: {
                if (isNaN(chart.zoomXMin)) return
                var r = chart.zoomXMax - chart.zoomXMin
                chart.roiXMin = chart.zoomXMin + r * 0.25
                chart.roiXMax = chart.zoomXMin + r * 0.75
            }
        }

        MenuSeparator { contentItem: Rectangle { implicitHeight: 1; color: chart.colors.border || "#334155" } }

        // ── Thresholds ──
        BmsMenuItem {
            text: chart.showThresholdY ? "Ocultar umbral Y" : "Mostrar umbral Y"
            iconName: "fa5s.minus"
            iconColor: chart.thresholdColor
            onTriggered: {
                chart._ensureThresholdsInit()
                chart.showThresholdY = !chart.showThresholdY
            }
        }
        BmsMenuItem {
            text: chart.showThresholdX ? "Ocultar umbral X" : "Mostrar umbral X"
            iconName: "fa5s.grip-lines-vertical"
            iconColor: chart.thresholdColor
            onTriggered: {
                chart._ensureThresholdsInit()
                chart.showThresholdX = !chart.showThresholdX
            }
        }
        BmsMenuItem {
            text: "Centrar umbrales"
            iconName: "fa5s.crosshairs"
            iconColor: chart.thresholdColor
            enabled: chart.showThresholdX || chart.showThresholdY
            onTriggered: {
                if (!isNaN(chart.zoomXMin))
                    chart.thresholdX = (chart.zoomXMin + chart.zoomXMax) / 2.0
                if (!isNaN(chart.zoomYMin))
                    chart.thresholdY = (chart.zoomYMin + chart.zoomYMax) / 2.0
            }
        }

        MenuSeparator { contentItem: Rectangle { implicitHeight: 1; color: chart.colors.border || "#334155" } }

        // ── Export / Clipboard ──
        BmsMenuItem {
            text: "Guardar como PNG…"
            iconName: "fa5s.image"
            iconColor: "#22c55e"
            onTriggered: savePngDialog.open()
        }
        BmsMenuItem {
            text: "Guardar como CSV…"
            iconName: "fa5s.file-alt"
            iconColor: "#22c55e"
            onTriggered: saveCsvDialog.open()
        }
        BmsMenuItem {
            text: "Copiar al portapapeles"
            iconName: "fa5s.copy"
            onTriggered: {
                if (!bmsGraphProvider) return
                bmsGraphProvider.copyToClipboard(
                    chart._safeKey(),
                    chart.colors.graphBg || "#0f172a",
                    chart.colors.graphGrid || "#1e293b",
                    chart.colors.text || "#e2e8f0",
                    chart.title || ""
                )
            }
        }

        MenuSeparator { contentItem: Rectangle { implicitHeight: 1; color: chart.colors.border || "#334155" } }

        BmsMenuItem {
            text: "Recargar"
            iconName: "fa5s.sync-alt"
            onTriggered: { chart._syncData(); chart._initRange(); chart.reload() }
        }
    }

    FileDialog {
        id: savePngDialog
        title: "Guardar gráfica como PNG"
        fileMode: FileDialog.SaveFile
        nameFilters: ["PNG (*.png)"]
        defaultSuffix: "png"
        currentFile: "file:///" + (chart.title || chart._safeKey()).replace(/[^a-zA-Z0-9_\-]/g, "_") + ".png"
        onAccepted: {
            if (!bmsGraphProvider) return
            bmsGraphProvider.saveAsPng(
                chart._safeKey(),
                selectedFile.toString(),
                chart.colors.graphBg || "#0f172a",
                chart.colors.graphGrid || "#1e293b",
                chart.colors.text || "#e2e8f0",
                chart.title || "",
                1600, 900
            )
        }
    }

    FileDialog {
        id: saveCsvDialog
        title: "Guardar datos como CSV"
        fileMode: FileDialog.SaveFile
        nameFilters: ["CSV (*.csv)"]
        defaultSuffix: "csv"
        currentFile: "file:///" + (chart.title || chart._safeKey()).replace(/[^a-zA-Z0-9_\-]/g, "_") + ".csv"
        onAccepted: {
            if (!bmsGraphProvider) return
            bmsGraphProvider.exportCsv(chart._safeKey(), selectedFile.toString())
        }
    }

    // Stats dialog
    Dialog {
        id: statsDialog
        title: chart.title || "Estadísticas"
        modal: true
        parent: Overlay.overlay
        anchors.centerIn: Overlay.overlay
        width: Math.min(560, (parent ? parent.width : 560) * 0.8)
        height: Math.min(520, (parent ? parent.height : 520) * 0.8)
        standardButtons: Dialog.Close

        background: Rectangle {
            color: chart.colors.surface || "#282840"
            radius: 12
            border.color: chart.colors.border || "#334155"
            border.width: 1
        }

        contentItem: Flickable {
            clip: true
            contentWidth: statsDialogBody.width
            contentHeight: statsDialogBody.implicitHeight
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Text {
                id: statsDialogBody
                width: statsDialog.availableWidth
                wrapMode: Text.NoWrap
                color: chart.colors.text || "#e2e8f0"
                font.family: "Consolas, Menlo, monospace"
                font.pixelSize: 12
                textFormat: Text.PlainText
            }
        }
    }

    // ── Floating series visibility panel ──
    Popup {
        id: seriesPanel
        parent: chart
        x: Math.max(8, chart.width - width - 12)
        y: 42
        width: 230
        height: Math.min(chart.height - 60, Math.max(120, seriesCol.implicitHeight + 56))
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

        background: Rectangle {
            color: (chart.colors.surface || "#0f172a") + "f2"
            radius: 10
            border.color: chart.colors.border || "#334155"
            border.width: 1
        }

        contentItem: Item {
            Row {
                id: spHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 8
                spacing: 8
                Text {
                    text: "Series visibles"
                    color: chart.colors.accent || "#06b6d4"
                    font.pixelSize: 12; font.bold: true
                    anchors.verticalCenter: parent.verticalCenter
                }
                Item { width: parent.width - spCloseX.width - 110; height: 1 }
                Text {
                    id: spAllBtn
                    text: "Todas"
                    color: chart.colors.accent || "#06b6d4"
                    font.pixelSize: 11; font.underline: true
                    anchors.verticalCenter: parent.verticalCenter
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: { chart.hiddenSeries = []; chart._syncData(); chart._initRange(); chart.reload() }
                    }
                }
                Text {
                    id: spCloseX
                    text: "✕"
                    color: chart.colors.textSecondary || "#94a3b8"
                    font.pixelSize: 14; font.bold: true
                    anchors.verticalCenter: parent.verticalCenter
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: seriesPanel.close() }
                }
            }

            Flickable {
                anchors.top: spHeader.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 8
                anchors.topMargin: 4
                clip: true
                contentHeight: seriesCol.implicitHeight
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                Column {
                    id: seriesCol
                    width: parent.width
                    spacing: 4
                    Repeater {
                        model: chart.series || []
                        Row {
                            spacing: 8
                            width: parent.width
                            property int sIdx: index
                            property bool sHidden: (chart.hiddenSeries || []).indexOf(index) !== -1

                            Rectangle {
                                width: 16; height: 16; radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                border.color: chart.colors.border || "#334155"
                                border.width: 1
                                color: parent.sHidden ? "transparent" : (chart.colors.accent || "#06b6d4")
                                Text {
                                    anchors.centerIn: parent
                                    visible: !parent.parent.sHidden
                                    text: "✓"; color: "#0b1220"; font.pixelSize: 12; font.bold: true
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: chart.toggleSeriesVisible(parent.parent.sIdx)
                                }
                            }
                            Text {
                                text: modelData.name || ("Serie " + (index + 1))
                                color: parent.sHidden ? (chart.colors.textSecondary || "#64748b")
                                                      : (chart.colors.text || "#e2e8f0")
                                font.pixelSize: 12
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 30
                                elide: Text.ElideRight
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: chart.toggleSeriesVisible(parent.parent.sIdx)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Custom time-range dialog ──
    Dialog {
        id: timeRangeDialog
        title: "Rango temporal"
        modal: true
        anchors.centerIn: parent
        width: 360
        standardButtons: Dialog.Ok | Dialog.Cancel

        property string initialFrom: ""
        property string initialTo: ""

        function _fmt(x) {
            if (isNaN(x)) return ""
            if (chart.showTimeAxis) {
                var d = new Date(x * 1000)
                if (isNaN(d.getTime())) return ""
                return Qt.formatDateTime(d, "yyyy-MM-dd hh:mm:ss")
            }
            return Number(x).toFixed(2)
        }
        function _parse(s) {
            if (!s) return NaN
            if (chart.showTimeAxis) {
                var d = Date.fromLocaleString(Qt.locale(), s, "yyyy-MM-dd hh:mm:ss")
                if (!isNaN(d.getTime())) return d.getTime() / 1000
                // Fallback: try plain number (unix seconds)
                var n = parseFloat(s)
                return isNaN(n) ? NaN : n
            }
            var v = parseFloat(s)
            return isNaN(v) ? NaN : v
        }

        function openForChart() {
            var lo = !isNaN(chart.zoomXMin) ? chart.zoomXMin : chart.dataXMin
            var hi = !isNaN(chart.zoomXMax) ? chart.zoomXMax : chart.dataXMax
            initialFrom = _fmt(lo)
            initialTo = _fmt(hi)
            fromField.text = initialFrom
            toField.text = initialTo
            open()
        }

        background: Rectangle {
            color: chart.colors.surface || "#0f172a"
            radius: 10
            border.color: chart.colors.border || "#334155"
            border.width: 1
        }

        contentItem: Column {
            spacing: 10
            padding: 14

            Text {
                text: chart.showTimeAxis
                    ? "Introduce fechas (yyyy-MM-dd hh:mm:ss) o segundos Unix."
                    : "Introduce los valores mínimo y máximo de X."
                color: chart.colors.textSecondary || "#94a3b8"
                font.pixelSize: 11
                wrapMode: Text.WordWrap
                width: timeRangeDialog.width - 28
            }
            Row {
                spacing: 8
                Text {
                    text: "Desde:"; width: 60
                    color: chart.colors.text || "#e2e8f0"; font.pixelSize: 12
                    anchors.verticalCenter: parent.verticalCenter
                }
                TextField {
                    id: fromField
                    width: timeRangeDialog.width - 100
                    font.pixelSize: 12
                    color: chart.colors.text || "#e2e8f0"
                    background: Rectangle {
                        color: chart.colors.graphBg || "#0b1220"
                        border.color: chart.colors.border || "#334155"
                        radius: 4
                    }
                }
            }
            Row {
                spacing: 8
                Text {
                    text: "Hasta:"; width: 60
                    color: chart.colors.text || "#e2e8f0"; font.pixelSize: 12
                    anchors.verticalCenter: parent.verticalCenter
                }
                TextField {
                    id: toField
                    width: timeRangeDialog.width - 100
                    font.pixelSize: 12
                    color: chart.colors.text || "#e2e8f0"
                    background: Rectangle {
                        color: chart.colors.graphBg || "#0b1220"
                        border.color: chart.colors.border || "#334155"
                        radius: 4
                    }
                }
            }
        }

        onAccepted: {
            var lo = _parse(fromField.text)
            var hi = _parse(toField.text)
            chart.applyTimeRange(lo, hi)
        }
    }
}
