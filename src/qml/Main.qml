import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import QtQuick.Dialogs

ApplicationWindow {
    id: root
    visible: true
    width: 1280
    height: 800
    minimumWidth: 900
    minimumHeight: 600
    title: tr("app_title")

    // ── Reactive theme colors ──
    property var colors: themeManager ? themeManager.colors() : ({})
    property bool sidebarExpanded: true
    property int sidebarFullWidth: 280
    property int sidebarCollapsedWidth: 64

    // ── Multi-graph selection (up to 4) ──
    property var selectedGraphIds: []
    property string focusedGraphId: ""
    property int selectionVersion: 0   // bump to force re-evaluation
    property string fullscreenGraphId: ""   // empty = no fullscreen
    property string contextMenuGraphId: ""  // tracks which panel opened the menu
    property string renameGraphId: ""       // tracks which graph is being renamed
    property int selectedColumn: -1          // selected column index for multi-col CSV
    property var pendingColumns: []          // columns detected in multi-col CSV

    function isSelected(gid) {
        var v = selectionVersion
        return selectedGraphIds.indexOf(gid) >= 0
    }
    function selectionIndex(gid) {
        var v = selectionVersion
        return selectedGraphIds.indexOf(gid) + 1   // 1-based
    }
    function setSelection(gid) {
        selectedGraphIds = [gid]
        focusedGraphId = gid
        selectionVersion++
    }
    function toggleSelection(gid) {
        var arr = selectedGraphIds.slice()
        var idx = arr.indexOf(gid)
        if (idx >= 0) {
            arr.splice(idx, 1)
            if (focusedGraphId === gid)
                focusedGraphId = arr.length > 0 ? arr[arr.length - 1] : ""
        } else {
            if (arr.length >= 4) return   // max 4
            arr.push(gid)
            focusedGraphId = gid
        }
        selectedGraphIds = arr
        selectionVersion++
    }
    function removeFromSelection(gid) {
        var arr = selectedGraphIds.slice()
        var idx = arr.indexOf(gid)
        if (idx >= 0) arr.splice(idx, 1)
        if (focusedGraphId === gid)
            focusedGraphId = arr.length > 0 ? arr[arr.length - 1] : ""
        selectedGraphIds = arr
        selectionVersion++
    }

    // ── Reactive language trigger ──
    property int langVersion: 0
    property string currentLang: translationManager ? translationManager.currentLanguage() : "es"
    function tr(key) {
        // Reference langVersion so QML re-evaluates bindings when it changes
        var v = langVersion
        return translationManager ? translationManager.t(key) : key
    }

    // Helper to build icon paths: image://icons/{name}/{color}/{size}
    function iconSource(name, color, size) {
        var c = (color || "#ffffff").replace("#", "")
        return "image://icons/" + name + "/" + c + "/" + size
    }

    Connections {
        target: themeManager
        function onThemeChanged() { colors = themeManager.colors() }
    }
    Connections {
        target: translationManager
        function onLanguageChanged() {
            langVersion++
            currentLang = translationManager.currentLanguage()
            refreshSidebar()
        }
    }
    Connections {
        target: graphManager
        function onGraphsChanged() { refreshSidebar() }
    }

    function refreshSidebar() {
        graphListModel.clear()
        var list = graphManager.getGraphList()
        for (var i = 0; i < list.length; i++) {
            graphListModel.append(list[i])
        }
    }

    Component.onCompleted: refreshSidebar()

    color: colors.background || "#1e1e2e"

    // ── Main Layout ──
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ═══════════════════════════════════════════
        //  LEFT SIDEBAR
        // ═══════════════════════════════════════════
        Rectangle {
            id: sidebar
            Layout.preferredWidth: sidebarExpanded ? sidebarFullWidth : sidebarCollapsedWidth
            Layout.fillHeight: true
            color: colors.sidebar || "#1a1a2e"
            clip: true
            z: 1

            Behavior on Layout.preferredWidth {
                NumberAnimation { duration: 280; easing.type: Easing.InOutCubic }
            }

            // Subtle right border
            Rectangle {
                width: 1
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                color: colors.border || "#334155"
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 0
                spacing: 0

                // ── App Header ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 64
                    color: colors.primary || "#7c3aed"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: sidebarExpanded ? 16 : 0
                        anchors.rightMargin: sidebarExpanded ? 8 : 0
                        spacing: sidebarExpanded ? 10 : 0

                        Behavior on anchors.leftMargin { NumberAnimation { duration: 250; easing.type: Easing.InOutCubic } }

                        Item {
                            Layout.preferredWidth: sidebarExpanded ? 28 : sidebar.width
                            Layout.preferredHeight: 28
                            Layout.alignment: Qt.AlignVCenter

                            Behavior on Layout.preferredWidth { NumberAnimation { duration: 250; easing.type: Easing.InOutCubic } }

                            Image {
                                anchors.centerIn: parent
                                source: iconSource("fa5s.chart-line", "#ffffff", 22)
                                sourceSize: Qt.size(22, 22)
                                smooth: true
                            }
                        }

                        Text {
                            text: tr("app_title")
                            color: "#ffffff"
                            font.pixelSize: 17
                            font.bold: true
                            Layout.fillWidth: true
                            visible: sidebarExpanded
                            opacity: sidebarExpanded ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                        }

                        // Toggle sidebar collapse
                        Rectangle {
                            width: 28; height: 28
                            radius: 6
                            color: toggleCollapseArea.containsMouse ? Qt.rgba(1,1,1,0.2) : "transparent"
                            visible: sidebarExpanded
                            opacity: sidebarExpanded ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }

                            Image {
                                id: collapseIcon
                                anchors.centerIn: parent
                                source: iconSource("fa5s.angle-double-left", "#ffffff", 14)
                                sourceSize: Qt.size(14, 14)
                                smooth: true
                            }

                            MouseArea {
                                id: toggleCollapseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: sidebarExpanded = false
                            }
                        }
                    }

                    // Click to expand when collapsed
                    MouseArea {
                        anchors.fill: parent
                        visible: !sidebarExpanded
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sidebarExpanded = true
                    }
                }

                // ── Graphs Section Header ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    color: "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: sidebarExpanded ? 16 : 0
                        anchors.rightMargin: sidebarExpanded ? 8 : 0
                        spacing: 8

                        Behavior on anchors.leftMargin { NumberAnimation { duration: 250; easing.type: Easing.InOutCubic } }

                        Item {
                            Layout.preferredWidth: sidebarExpanded ? 18 : sidebar.width
                            Layout.preferredHeight: 18
                            Layout.alignment: Qt.AlignVCenter

                            Behavior on Layout.preferredWidth { NumberAnimation { duration: 250; easing.type: Easing.InOutCubic } }

                            Image {
                                anchors.centerIn: parent
                                source: iconSource("fa5s.chart-area", colors.textSecondary || "#94a3b8", 15)
                                sourceSize: Qt.size(15, 15)
                                smooth: true
                            }
                        }

                        Text {
                            text: tr("graphs")
                            color: colors.textSecondary || "#94a3b8"
                            font.pixelSize: 12
                            font.bold: true
                            font.capitalization: Font.AllUppercase
                            Layout.fillWidth: true
                            verticalAlignment: Text.AlignVCenter
                            visible: sidebarExpanded
                            opacity: sidebarExpanded ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }

                        // Add Graph Button (expanded)
                        Rectangle {
                            width: 30; height: 30
                            radius: 8
                            color: addBtnArea.containsMouse ? (colors.primary || "#7c3aed") : (colors.hover || "#334155")
                            visible: sidebarExpanded
                            opacity: sidebarExpanded ? 1 : 0
                            Behavior on color { ColorAnimation { duration: 150 } }
                            Behavior on opacity { NumberAnimation { duration: 150 } }

                            Image {
                                anchors.centerIn: parent
                                source: iconSource("fa5s.plus", addBtnArea.containsMouse ? "#ffffff" : (colors.text || "#e2e8f0"), 14)
                                sourceSize: Qt.size(14, 14)
                                smooth: true
                            }

                            MouseArea {
                                id: addBtnArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: addGraphDialog.open()
                            }
                        }
                    }
                }

                // ── Add button when collapsed ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    color: "transparent"
                    visible: !sidebarExpanded

                    Rectangle {
                        anchors.centerIn: parent
                        width: 38; height: 38
                        radius: 8
                        color: addBtnCollArea.containsMouse ? (colors.primary || "#7c3aed") : (colors.hover || "#334155")
                        Behavior on color { ColorAnimation { duration: 150 } }

                        Image {
                            anchors.centerIn: parent
                            source: iconSource("fa5s.plus", addBtnCollArea.containsMouse ? "#ffffff" : (colors.text || "#e2e8f0"), 16)
                            sourceSize: Qt.size(16, 16)
                            smooth: true
                        }

                        MouseArea {
                            id: addBtnCollArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { sidebarExpanded = true; addGraphDialog.open() }
                        }
                    }
                }

                // ── Graph List ──
                ListView {
                    id: graphListView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: ListModel { id: graphListModel }
                    spacing: 2

                    delegate: Rectangle {
                        width: graphListView.width
                        height: 56
                        radius: 0
                        color: {
                            if (isSelected(model.id)) return Qt.rgba(
                                parseInt((colors.primary || "#7c3aed").substr(1,2),16)/255,
                                parseInt((colors.primary || "#7c3aed").substr(3,2),16)/255,
                                parseInt((colors.primary || "#7c3aed").substr(5,2),16)/255, 0.15)
                            if (graphItemArea.containsMouse) return colors.hover || "#334155"
                            return "transparent"
                        }
                        Behavior on color { ColorAnimation { duration: 120 } }

                        // Active indicator bar
                        Rectangle {
                            width: 3
                            height: parent.height
                            color: isSelected(model.id) ? (colors.primary || "#7c3aed") : "transparent"
                            anchors.left: parent.left
                        }

                        // ── Selection badge (numbered) ──
                        Rectangle {
                            visible: isSelected(model.id)
                            width: 22; height: 22
                            radius: 11
                            color: model.id === focusedGraphId ? (colors.primary || "#7c3aed") : (colors.accent || "#06b6d4")
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.rightMargin: sidebarExpanded ? 10 : 4
                            anchors.topMargin: 4
                            z: 5

                            Text {
                                anchors.centerIn: parent
                                text: selectionIndex(model.id).toString()
                                color: "#ffffff"
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: sidebarExpanded ? 16 : 0
                            anchors.rightMargin: sidebarExpanded ? 12 : 0
                            spacing: sidebarExpanded ? 10 : 0

                            Behavior on anchors.leftMargin { NumberAnimation { duration: 250; easing.type: Easing.InOutCubic } }

                            // Graph icon
                            Rectangle {
                                Layout.preferredWidth: sidebarExpanded ? 36 : sidebar.width
                                Layout.preferredHeight: 36
                                Layout.alignment: Qt.AlignVCenter
                                radius: 8
                                color: Qt.rgba(
                                    parseInt((colors.accent || "#06b6d4").substr(1,2),16)/255,
                                    parseInt((colors.accent || "#06b6d4").substr(3,2),16)/255,
                                    parseInt((colors.accent || "#06b6d4").substr(5,2),16)/255, 0.15)

                                Behavior on Layout.preferredWidth { NumberAnimation { duration: 250; easing.type: Easing.InOutCubic } }

                                Image {
                                    anchors.centerIn: parent
                                    source: iconSource("fa5s.chart-bar", colors.accent || "#06b6d4", 16)
                                    sourceSize: Qt.size(16, 16)
                                    smooth: true
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                visible: sidebarExpanded
                                opacity: sidebarExpanded ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 150 } }

                                Text {
                                    text: model.name
                                    color: colors.text || "#e2e8f0"
                                    font.pixelSize: 14
                                    font.weight: isSelected(model.id) ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: model.log_file ? model.log_file.split("/").pop().split("\\").pop() : ""
                                    color: colors.textSecondary || "#94a3b8"
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            // Delete button
                            Rectangle {
                                width: 28; height: 28
                                radius: 6
                                color: delArea.containsMouse ? (colors.danger || "#ef4444") : "transparent"
                                visible: sidebarExpanded && (graphItemArea.containsMouse || isSelected(model.id))
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Image {
                                    anchors.centerIn: parent
                                    source: iconSource("fa5s.trash-alt", delArea.containsMouse ? "#ffffff" : (colors.textSecondary || "#94a3b8"), 12)
                                    sourceSize: Qt.size(12, 12)
                                    smooth: true
                                }

                                MouseArea {
                                    id: delArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        graphManager.removeGraph(model.id)
                                        removeFromSelection(model.id)
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: graphItemArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            propagateComposedEvents: true
                            z: -1
                            onClicked: function(mouse) {
                                if (mouse.modifiers & Qt.ControlModifier) {
                                    toggleSelection(model.id)
                                } else {
                                    setSelection(model.id)
                                }
                            }
                        }
                    }

                    // Empty state
                    Column {
                        anchors.centerIn: parent
                        spacing: 8
                        visible: graphListModel.count === 0

                        Image {
                            anchors.horizontalCenter: parent.horizontalCenter
                            source: iconSource("fa5s.inbox", colors.textSecondary || "#94a3b8", 28)
                            sourceSize: Qt.size(28, 28)
                            smooth: true
                            opacity: 0.5
                        }
                        Text {
                            text: sidebarExpanded ? (tr("no_graphs")) : ""
                            color: colors.textSecondary || "#94a3b8"
                            font.pixelSize: 12
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                    }
                }

                // ── Separator ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: colors.border || "#334155"
                }

                // ── Settings Button ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 56
                    color: settingsArea.containsMouse ? (colors.hover || "#334155") : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: sidebarExpanded ? 16 : 0
                        anchors.rightMargin: sidebarExpanded ? 16 : 0
                        spacing: sidebarExpanded ? 12 : 0

                        Behavior on anchors.leftMargin { NumberAnimation { duration: 250; easing.type: Easing.InOutCubic } }

                        Item {
                            Layout.preferredWidth: sidebarExpanded ? 22 : sidebar.width
                            Layout.preferredHeight: 22
                            Layout.alignment: Qt.AlignVCenter

                            Behavior on Layout.preferredWidth { NumberAnimation { duration: 250; easing.type: Easing.InOutCubic } }

                            Image {
                                anchors.centerIn: parent
                                source: iconSource("fa5s.cog", colors.text || "#e2e8f0", 18)
                                sourceSize: Qt.size(18, 18)
                                smooth: true
                            }
                        }

                        Text {
                            text: tr("settings")
                            color: colors.text || "#e2e8f0"
                            font.pixelSize: 14
                            Layout.fillWidth: true
                            visible: sidebarExpanded
                            opacity: sidebarExpanded ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }
                    }

                    MouseArea {
                        id: settingsArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: settingsDrawer.open()
                    }
                }

                // ── Expand chevron (collapsed) ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    color: expandBtnArea.containsMouse ? (colors.hover || "#334155") : "transparent"
                    visible: !sidebarExpanded
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Image {
                        anchors.centerIn: parent
                        source: iconSource("fa5s.angle-double-right", colors.textSecondary || "#94a3b8", 16)
                        sourceSize: Qt.size(16, 16)
                        smooth: true
                    }

                    MouseArea {
                        id: expandBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sidebarExpanded = true
                    }
                }
            }
        }

        // ═══════════════════════════════════════════
        //  MAIN CONTENT AREA
        // ═══════════════════════════════════════════
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: colors.background || "#1e1e2e"

            // Placeholder when no graph selected
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 16
                visible: selectedGraphIds.length === 0 && selectionVersion >= 0

                Image {
                    source: iconSource("fa5s.chart-line", colors.textSecondary || "#94a3b8", 72)
                    sourceSize: Qt.size(72, 72)
                    smooth: true
                    Layout.alignment: Qt.AlignHCenter
                    opacity: 0.35
                }
                Text {
                    text: tr("graph_placeholder")
                    color: colors.textSecondary || "#94a3b8"
                    font.pixelSize: 18
                    Layout.alignment: Qt.AlignHCenter
                }
                Text {
                    text: tr("multi_select_hint")
                    color: colors.textSecondary || "#94a3b8"
                    font.pixelSize: 13
                    Layout.alignment: Qt.AlignHCenter
                    opacity: 0.7
                }
            }

            // ── Fullscreen single graph ──
            Loader {
                anchors.fill: parent
                anchors.margins: 8
                active: fullscreenGraphId !== "" && selectedGraphIds.indexOf(fullscreenGraphId) >= 0
                visible: active
                sourceComponent: graphPanelComponent
                onLoaded: item.graphId = fullscreenGraphId
            }

            // ── Dynamic Graph Grid (Repeater-based) ──
            GridLayout {
                anchors.fill: parent
                anchors.margins: 16
                visible: fullscreenGraphId === "" && selectedGraphIds.length > 0 && selectionVersion >= 0
                columns: selectedGraphIds.length <= 1 ? 1 : 2
                rowSpacing: 12
                columnSpacing: 12

                Repeater {
                    model: selectedGraphIds

                    Loader {
                        required property string modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.columnSpan: (selectedGraphIds.length === 3 && index === 2) ? 2 : 1
                        sourceComponent: graphPanelComponent
                        onLoaded: {
                            item.graphId = modelData
                        }
                    }
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  GRAPH PANEL COMPONENT (reusable)
    // ═══════════════════════════════════════════
    Component {
        id: graphPanelComponent

        Rectangle {
            id: panel
            property string graphId: ""
            property string combineIds: ""    // "id1+id2" when combined
            property string combineTitle: ""  // title for combined view
            property string graphType: "line" // line|scatter|line_dots|bar|area|step|moving_avg|trend

            // Axis unit labels (parsed from log header)
            property string xUnit: ""
            property string yUnit: ""
            property bool showUnits: true

            // Zoom state (NaN = auto / full range)
            property real zoomXMin: NaN
            property real zoomXMax: NaN
            property real zoomYMin: NaN
            property real zoomYMax: NaN
            property real fullXMin: NaN
            property real fullXMax: NaN
            property real fullYMin: NaN
            property real fullYMax: NaN
            property bool isZoomed: !isNaN(zoomXMin)

            // ── Marker & Area annotation colors ──
            readonly property var markerColors: ["#ef4444", "#f59e0b", "#10b981", "#3b82f6", "#ec4899", "#8b5cf6"]
            property int nextMarkerIdx: 0

            // Models: markers {dataX, color}, vAreas {x1,x2,color}, hAreas {y1,y2,color}
            ListModel { id: markersModel }
            ListModel { id: vAreasModel }
            ListModel { id: hAreasModel }

            function addMarker() {
                if (isNaN(zoomXMin)) return
                var midX = (zoomXMin + zoomXMax) / 2
                var c = markerColors[nextMarkerIdx % markerColors.length]
                nextMarkerIdx++
                markersModel.append({ dataX: midX, mcolor: c })
            }

            function addVerticalArea() {
                if (isNaN(zoomXMin)) return
                var range = zoomXMax - zoomXMin
                var c = markerColors[nextMarkerIdx % markerColors.length]
                nextMarkerIdx++
                vAreasModel.append({ x1: zoomXMin + range * 0.3, x2: zoomXMin + range * 0.7, acolor: c })
            }

            function addHorizontalArea() {
                if (isNaN(zoomYMin)) return
                var range = zoomYMax - zoomYMin
                var c = markerColors[nextMarkerIdx % markerColors.length]
                nextMarkerIdx++
                hAreasModel.append({ y1: zoomYMin + range * 0.3, y2: zoomYMin + range * 0.7, acolor: c })
            }

            function clearAnnotations() {
                markersModel.clear()
                vAreasModel.clear()
                hAreasModel.clear()
                nextMarkerIdx = 0
            }

            // Convert data coordinates to pixel offsets inside panelGraphImage
            function dataToPixelX(dataX) {
                if (isNaN(zoomXMin) || zoomXMax === zoomXMin) return 0
                var norm = (dataX - zoomXMin) / (zoomXMax - zoomXMin)
                return panelGraphImage.plotLeft * panelGraphImage.width
                     + norm * (panelGraphImage.plotRight - panelGraphImage.plotLeft) * panelGraphImage.width
            }
            function dataToPixelY(dataY) {
                if (isNaN(zoomYMin) || zoomYMax === zoomYMin) return 0
                var norm = 1.0 - (dataY - zoomYMin) / (zoomYMax - zoomYMin)
                return panelGraphImage.plotTop * panelGraphImage.height
                     + norm * (panelGraphImage.plotBottom - panelGraphImage.plotTop) * panelGraphImage.height
            }
            function pixelToDataX(px) {
                var plotW = (panelGraphImage.plotRight - panelGraphImage.plotLeft) * panelGraphImage.width
                var plotStartX = panelGraphImage.plotLeft * panelGraphImage.width
                var norm = (px - plotStartX) / plotW
                return zoomXMin + norm * (zoomXMax - zoomXMin)
            }
            function pixelToDataY(py) {
                var plotH = (panelGraphImage.plotBottom - panelGraphImage.plotTop) * panelGraphImage.height
                var plotStartY = panelGraphImage.plotTop * panelGraphImage.height
                var norm = (py - plotStartY) / plotH
                return zoomYMax - norm * (zoomYMax - zoomYMin)
            }

            radius: 12
            color: colors.surface || "#282840"
            border.color: graphId === focusedGraphId ? (colors.primary || "#7c3aed") : "transparent"
            border.width: graphId === focusedGraphId ? 2 : 0

            Behavior on border.color { ColorAnimation { duration: 200 } }

            function initDataRange() {
                if (!graphWidgetProvider || graphId === "") return
                var rangeStr = graphWidgetProvider.getDataRange(graphId)
                if (rangeStr === "") return
                var r = JSON.parse(rangeStr)
                fullXMin = r.xmin; fullXMax = r.xmax
                fullYMin = r.ymin; fullYMax = r.ymax
                // If not zoomed, copy to zoom
                if (isNaN(zoomXMin)) {
                    zoomXMin = r.xmin; zoomXMax = r.xmax
                    zoomYMin = r.ymin; zoomYMax = r.ymax
                }
            }

            function resetZoom() {
                zoomXMin = fullXMin; zoomXMax = fullXMax
                zoomYMin = fullYMin; zoomYMax = fullYMax
                panelGraphImage.refreshGraph()
            }

            onGraphIdChanged: {
                if (graphId !== "") {
                    zoomXMin = NaN; zoomXMax = NaN
                    zoomYMin = NaN; zoomYMax = NaN
                    // Load units from log header
                    var units = graphManager.getGraphUnits(graphId)
                    xUnit = units.x_unit || ""
                    yUnit = units.y_unit || ""
                    initDataRange()
                    panelGraphImage.reload()
                }
            }

            // Click to focus (title bar area handles it; graph area handled by graphMouseArea)
            // No full-panel MouseArea — lets graphMouseArea receive wheel/hover events

            // ── Right-click context menu ──
            Menu {
                id: panelContextMenu

                background: Rectangle {
                    implicitWidth: 220
                    color: colors.surface || "#282840"
                    radius: 10
                    border.color: colors.border || "#334155"
                    border.width: 1
                }

                MenuItem {
                    text: tr("save_as_png")
                    icon.source: iconSource("fa5s.image", colors.text || "#e2e8f0", 14)
                    onTriggered: {
                        contextMenuGraphId = panel.graphId
                        savePngDialog.open()
                    }
                    background: Rectangle {
                        color: parent.highlighted ? (colors.hover || "#334155") : "transparent"
                        radius: 6
                    }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: tr("save_as_csv")
                    onTriggered: {
                        contextMenuGraphId = panel.graphId
                        saveCsvDialog.open()
                    }
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: tr("copy_clipboard")
                    onTriggered: {
                        if (!graphWidgetProvider) return
                        graphWidgetProvider.copyGraphToClipboard(
                            panel.graphId,
                            colors.graphBg || "#0f172a",
                            colors.graphGrid || "#1e293b",
                            colors.accent || "#06b6d4",
                            colors.text || "#e2e8f0",
                            graphManager.getGraphMeta(panel.graphId).name || ""
                        )
                        toastText.text = tr("copied_ok")
                        toastPopup.open()
                    }
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuSeparator {
                    contentItem: Rectangle { implicitHeight: 1; color: colors.border || "#334155" }
                }
                MenuItem {
                    text: tr("show_stats")
                    onTriggered: {
                        if (!graphWidgetProvider) return
                        var meta = graphManager.getGraphMeta(panel.graphId)
                        statsDialogTitle.text = meta.name || panel.graphId
                        statsDialogBody.text = graphWidgetProvider.getGraphStats(panel.graphId)
                        statsDialog.open()
                    }
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: tr("rename_graph")
                    onTriggered: {
                        renameGraphId = panel.graphId
                        var meta = graphManager.getGraphMeta(panel.graphId)
                        renameField.text = meta.name || panel.graphId
                        renameDialog.open()
                        renameField.selectAll()
                        renameField.forceActiveFocus()
                    }
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: tr("reload_data")
                    onTriggered: panelGraphImage.reload()
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: fullscreenGraphId === panel.graphId ? tr("exit_fullscreen") : tr("fullscreen")
                    onTriggered: {
                        fullscreenGraphId = (fullscreenGraphId === panel.graphId) ? "" : panel.graphId
                    }
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: tr("reset_zoom")
                    enabled: panel.isZoomed
                    onTriggered: panel.resetZoom()
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text {
                        text: parent.text
                        color: parent.enabled ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8")
                        font.pixelSize: 13; leftPadding: 8
                    }
                }
                MenuItem {
                    text: panel.showUnits ? tr("hide_units") : tr("show_units")
                    enabled: panel.xUnit !== "" || panel.yUnit !== ""
                    onTriggered: { panel.showUnits = !panel.showUnits; panelGraphImage.refreshGraph() }
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text {
                        text: parent.text
                        color: parent.enabled ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8")
                        font.pixelSize: 13; leftPadding: 8
                    }
                }
                MenuSeparator {
                    contentItem: Rectangle { implicitHeight: 1; color: colors.border || "#334155" }
                }

                // ── Markers & Areas of interest ──
                MenuItem {
                    text: tr("add_marker")
                    onTriggered: panel.addMarker()
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: tr("add_v_area")
                    onTriggered: panel.addVerticalArea()
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: tr("add_h_area")
                    onTriggered: panel.addHorizontalArea()
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: tr("clear_annotations")
                    enabled: markersModel.count > 0 || vAreasModel.count > 0 || hAreasModel.count > 0
                    onTriggered: panel.clearAnnotations()
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text {
                        text: parent.text
                        color: parent.enabled ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8")
                        font.pixelSize: 13; leftPadding: 8
                    }
                }
                MenuSeparator {
                    contentItem: Rectangle { implicitHeight: 1; color: colors.border || "#334155" }
                }

                // ── Graph type submenu ──
                Menu {
                    id: graphTypeSubmenu
                    title: tr("graph_type")

                    background: Rectangle {
                        implicitWidth: 210
                        color: colors.surface || "#282840"
                        radius: 10
                        border.color: colors.border || "#334155"
                        border.width: 1
                    }

                    MenuItem {
                        text: (panel.graphType === "line" ? "● " : "  ") + tr("type_line")
                        onTriggered: { panel.graphType = "line"; panelGraphImage.refreshGraph() }
                        background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                        contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                    }
                    MenuItem {
                        text: (panel.graphType === "scatter" ? "● " : "  ") + tr("type_scatter")
                        onTriggered: { panel.graphType = "scatter"; panelGraphImage.refreshGraph() }
                        background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                        contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                    }
                    MenuItem {
                        text: (panel.graphType === "line_dots" ? "● " : "  ") + tr("type_line_dots")
                        onTriggered: { panel.graphType = "line_dots"; panelGraphImage.refreshGraph() }
                        background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                        contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                    }
                    MenuItem {
                        text: (panel.graphType === "bar" ? "● " : "  ") + tr("type_bar")
                        onTriggered: { panel.graphType = "bar"; panelGraphImage.refreshGraph() }
                        background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                        contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                    }
                    MenuItem {
                        text: (panel.graphType === "area" ? "● " : "  ") + tr("type_area")
                        onTriggered: { panel.graphType = "area"; panelGraphImage.refreshGraph() }
                        background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                        contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                    }
                    MenuItem {
                        text: (panel.graphType === "step" ? "● " : "  ") + tr("type_step")
                        onTriggered: { panel.graphType = "step"; panelGraphImage.refreshGraph() }
                        background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                        contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                    }
                    MenuSeparator {
                        contentItem: Rectangle { implicitHeight: 1; color: colors.border || "#334155" }
                    }
                    MenuItem {
                        text: (panel.graphType === "moving_avg" ? "● " : "  ") + tr("type_moving_avg")
                        onTriggered: { panel.graphType = "moving_avg"; panelGraphImage.refreshGraph() }
                        background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                        contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                    }
                    MenuItem {
                        text: (panel.graphType === "trend" ? "● " : "  ") + tr("type_trend")
                        onTriggered: { panel.graphType = "trend"; panelGraphImage.refreshGraph() }
                        background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                        contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                    }
                }
                MenuSeparator {
                    contentItem: Rectangle { implicitHeight: 1; color: colors.border || "#334155" }
                }

                // ── Combine with... submenu ──
                Menu {
                    id: combineSubmenu
                    title: tr("combine_with")

                    background: Rectangle {
                        implicitWidth: 200
                        color: colors.surface || "#282840"
                        radius: 10
                        border.color: colors.border || "#334155"
                        border.width: 1
                    }

                    Instantiator {
                        model: graphListModel
                        delegate: MenuItem {
                            visible: model.id !== panel.graphId
                            height: visible ? implicitHeight : 0
                            text: model.name
                            onTriggered: {
                                // Build combined IDs and title
                                var ids = panel.graphId + "+" + model.id
                                var meta1 = graphManager.getGraphMeta(panel.graphId)
                                var meta2 = graphManager.getGraphMeta(model.id)
                                var combinedTitle = (meta1.name || panel.graphId) + " + " + (meta2.name || model.id)
                                panel.combineIds = ids
                                panel.combineTitle = combinedTitle
                                panelGraphImage.showCombined(ids, combinedTitle)
                            }
                            background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                            contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                        }
                        onObjectAdded: function(index, object) { combineSubmenu.insertItem(index, object) }
                        onObjectRemoved: function(index, object) { combineSubmenu.removeItem(object) }
                    }
                }

                MenuSeparator {
                    contentItem: Rectangle { implicitHeight: 1; color: colors.border || "#334155" }
                    visible: selectedGraphIds.length > 1
                }
                MenuItem {
                    text: tr("remove_from_view")
                    visible: selectedGraphIds.length > 1
                    height: visible ? implicitHeight : 0
                    onTriggered: removeFromSelection(panel.graphId)
                    background: Rectangle { color: parent.highlighted ? (colors.danger || "#ef4444") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: parent.highlighted ? "#ffffff" : (colors.danger || "#ef4444"); font.pixelSize: 13; leftPadding: 8 }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

                // Title bar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42
                    radius: 8
                    color: colors.background || "#1e1e2e"

                    // Focus + right-click on title bar
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        z: -1  // below buttons
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.RightButton) {
                                contextMenuGraphId = panel.graphId
                                panelContextMenu.popup()
                            } else {
                                focusedGraphId = panel.graphId
                            }
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 8

                        // Numbered badge
                        Rectangle {
                            width: 24; height: 24
                            radius: 12
                            color: panel.graphId === focusedGraphId ? (colors.primary || "#7c3aed") : (colors.accent || "#06b6d4")

                            Text {
                                anchors.centerIn: parent
                                text: {
                                    var sv = selectionVersion
                                    var idx = selectedGraphIds.indexOf(panel.graphId)
                                    return (idx + 1).toString()
                                }
                                color: "#ffffff"
                                font.pixelSize: 12
                                font.bold: true
                            }
                        }

                        Image {
                            source: iconSource("fa5s.chart-bar", colors.accent || "#06b6d4", 14)
                            sourceSize: Qt.size(14, 14)
                            smooth: true
                        }

                        Text {
                            text: {
                                if (panel.combineTitle) return panel.combineTitle
                                if (!graphManager || panel.graphId === "") return ""
                                var meta = graphManager.getGraphMeta(panel.graphId)
                                return meta.name || panel.graphId
                            }
                            color: colors.text || "#e2e8f0"
                            font.pixelSize: 14
                            font.bold: true
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        // Refresh button
                        Rectangle {
                            width: 28; height: 28
                            radius: 6
                            color: panelRefreshArea.containsMouse ? (colors.hover || "#334155") : "transparent"
                            Behavior on color { ColorAnimation { duration: 150 } }

                            Image {
                                anchors.centerIn: parent
                                source: iconSource("fa5s.sync-alt", colors.text || "#e2e8f0", 12)
                                sourceSize: Qt.size(12, 12)
                                smooth: true
                            }
                            MouseArea {
                                id: panelRefreshArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panelGraphImage.reload()
                            }
                        }

                        // Remove from view button
                        Rectangle {
                            width: 28; height: 28
                            radius: 6
                            color: panelCloseArea.containsMouse ? (colors.danger || "#ef4444") : "transparent"
                            visible: selectedGraphIds.length > 1
                            Behavior on color { ColorAnimation { duration: 150 } }

                            Image {
                                anchors.centerIn: parent
                                source: iconSource("fa5s.times", panelCloseArea.containsMouse ? "#ffffff" : (colors.textSecondary || "#94a3b8"), 12)
                                sourceSize: Qt.size(12, 12)
                                smooth: true
                            }
                            MouseArea {
                                id: panelCloseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: removeFromSelection(panel.graphId)
                            }
                        }
                    }
                }

                // Graph image
                Rectangle {
                    id: graphContainer
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 8
                    color: colors.graphBg || "#0f172a"
                    clip: true

                    Image {
                        id: panelGraphImage
                        anchors.fill: parent
                        anchors.margins: 6
                        fillMode: Image.PreserveAspectFit
                        cache: false
                        property int cacheBust: 0

                        // Approximate plot area margins inside image (pyqtgraph defaults roughly)
                        readonly property real plotLeft: 0.10
                        readonly property real plotRight: 0.95
                        readonly property real plotTop: 0.08
                        readonly property real plotBottom: 0.88

                        function buildSource() {
                            if (!graphManager || panel.graphId === "") return ""
                            var ids = panel.combineIds || panel.graphId
                            var titleText = panel.combineTitle || ""
                            if (!titleText) {
                                var meta = graphManager.getGraphMeta(panel.graphId)
                                titleText = meta.name || panel.graphId
                            }
                            var bg   = (colors.graphBg   || "#0f172a").replace("#", "")
                            var grid = (colors.graphGrid || "#1e293b").replace("#", "")
                            var line = (colors.accent    || "#06b6d4").replace("#", "")
                            var txt  = (colors.text      || "#e2e8f0").replace("#", "")
                            var t    = titleText.replace(/ /g, "_")
                            var tp   = panel.graphType || "line"

                            var zoom = "none"
                            if (!isNaN(panel.zoomXMin))
                                zoom = panel.zoomXMin + "," + panel.zoomXMax + "," + panel.zoomYMin + "," + panel.zoomYMax

                            var xl = (panel.showUnits && panel.xUnit) ? panel.xUnit.replace(/ /g, "_") : "nolabel"
                            var yl = (panel.showUnits && panel.yUnit) ? panel.yUnit.replace(/ /g, "_") : "nolabel"

                            return "image://graphs/" + ids + "/" + bg + "/" + grid + "/" + line + "/" + txt + "/" + t + "/" + tp + "/" + zoom + "/" + xl + "/" + yl + "/" + cacheBust
                        }

                        function refreshGraph() {
                            cacheBust++
                            source = buildSource()
                        }

                        function reload() {
                            panel.combineIds = ""
                            panel.combineTitle = ""
                            // Reset zoom on full reload
                            panel.zoomXMin = NaN; panel.zoomXMax = NaN
                            panel.zoomYMin = NaN; panel.zoomYMax = NaN
                            panel.initDataRange()
                            cacheBust++
                            source = buildSource()
                            if (graphWidgetProvider && panel.graphId !== "") {
                                var err = graphWidgetProvider.getGraphError(panel.graphId)
                                panelErrorText.text = err
                                panelErrorBg.visible = (err !== "")
                            }
                        }

                        function showCombined(ids, title) {
                            panel.combineIds = ids
                            panel.combineTitle = title
                            cacheBust++
                            source = buildSource()
                        }
                    }

                    // ── Zoom + Pan + Tooltip mouse interaction ──
                    MouseArea {
                        id: graphMouseArea
                        anchors.fill: panelGraphImage
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        propagateComposedEvents: true

                        property bool tooltipVisible: false
                        property real tooltipX: 0
                        property real tooltipY: 0
                        property string tooltipText: ""

                        // Pan state (middle-button drag)
                        property bool panning: false
                        property real panLastX: 0
                        property real panLastY: 0

                        // Forward right-click to panel
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.RightButton) {
                                contextMenuGraphId = panel.graphId
                                panelContextMenu.popup()
                            } else if (mouse.button === Qt.LeftButton) {
                                focusedGraphId = panel.graphId
                            }
                        }

                        onPressed: function(mouse) {
                            if (mouse.button === Qt.MiddleButton) {
                                panning = true
                                panLastX = mouse.x
                                panLastY = mouse.y
                                cursorShape = Qt.ClosedHandCursor
                                mouse.accepted = true
                            }
                        }

                        onReleased: function(mouse) {
                            if (mouse.button === Qt.MiddleButton) {
                                panning = false
                                cursorShape = Qt.ArrowCursor
                            }
                        }

                        onDoubleClicked: {
                            panel.resetZoom()
                        }

                        onWheel: function(wheel) {
                            if (isNaN(panel.zoomXMin)) return
                            var factor = wheel.angleDelta.y > 0 ? 0.8 : 1.25
                            var xRange = panel.zoomXMax - panel.zoomXMin
                            var yRange = panel.zoomYMax - panel.zoomYMin

                            // Zoom centered on mouse position
                            var normX = (mouseX / width)
                            var normY = (mouseY / height)
                            // Map to plot area
                            var plotNormX = (normX - panelGraphImage.plotLeft) / (panelGraphImage.plotRight - panelGraphImage.plotLeft)
                            var plotNormY = (normY - panelGraphImage.plotTop) / (panelGraphImage.plotBottom - panelGraphImage.plotTop)
                            plotNormX = Math.max(0, Math.min(1, plotNormX))
                            plotNormY = Math.max(0, Math.min(1, plotNormY))

                            var centerX = panel.zoomXMin + plotNormX * xRange
                            var centerY = panel.zoomYMax - plotNormY * yRange

                            var newXRange = xRange * factor
                            var newYRange = yRange * factor

                            panel.zoomXMin = centerX - plotNormX * newXRange
                            panel.zoomXMax = centerX + (1 - plotNormX) * newXRange
                            panel.zoomYMin = centerY - (1 - plotNormY) * newYRange
                            panel.zoomYMax = centerY + plotNormY * newYRange

                            panelGraphImage.refreshGraph()
                        }

                        onPositionChanged: function(mouse) {
                            // ── Middle-button pan ──
                            if (panning && !isNaN(panel.zoomXMin)) {
                                var dx = mouse.x - panLastX
                                var dy = mouse.y - panLastY
                                panLastX = mouse.x
                                panLastY = mouse.y

                                var plotW = (panelGraphImage.plotRight - panelGraphImage.plotLeft) * width
                                var plotH = (panelGraphImage.plotBottom - panelGraphImage.plotTop) * height
                                if (plotW <= 0 || plotH <= 0) return

                                var xRange = panel.zoomXMax - panel.zoomXMin
                                var yRange = panel.zoomYMax - panel.zoomYMin

                                var shiftX = -(dx / plotW) * xRange
                                var shiftY = (dy / plotH) * yRange

                                panel.zoomXMin += shiftX
                                panel.zoomXMax += shiftX
                                panel.zoomYMin += shiftY
                                panel.zoomYMax += shiftY

                                panelGraphImage.refreshGraph()
                                tooltipVisible = false
                                return
                            }

                            // ── Tooltip on hover ──
                            if (!graphWidgetProvider || panel.graphId === "" || isNaN(panel.zoomXMin)) {
                                tooltipVisible = false
                                return
                            }
                            // Only show tooltip inside approximate plot area
                            var normX = mouse.x / width
                            var normY = mouse.y / height
                            if (normX < panelGraphImage.plotLeft || normX > panelGraphImage.plotRight ||
                                normY < panelGraphImage.plotTop || normY > panelGraphImage.plotBottom) {
                                tooltipVisible = false
                                return
                            }
                            var plotNormX = (normX - panelGraphImage.plotLeft) / (panelGraphImage.plotRight - panelGraphImage.plotLeft)
                            var plotNormY = (normY - panelGraphImage.plotTop) / (panelGraphImage.plotBottom - panelGraphImage.plotTop)

                            var result = graphWidgetProvider.getNearestPoint(
                                panel.graphId, plotNormX, plotNormY,
                                panel.zoomXMin, panel.zoomXMax,
                                panel.zoomYMin, panel.zoomYMax
                            )
                            if (result === "") { tooltipVisible = false; return }
                            var pt = JSON.parse(result)
                            // Position tooltip at the data point's screen location
                            var screenX = panelGraphImage.plotLeft + pt.px * (panelGraphImage.plotRight - panelGraphImage.plotLeft)
                            var screenY = panelGraphImage.plotTop + pt.py * (panelGraphImage.plotBottom - panelGraphImage.plotTop)
                            tooltipX = screenX * width
                            tooltipY = screenY * height
                            var xLabel = panel.xUnit || "X"
                            var yLabel = panel.yUnit || "Y"
                            tooltipText = xLabel + ": " + pt.x + "\n" + yLabel + ": " + pt.y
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

                    // ── Tooltip popup ──
                    Rectangle {
                        id: tooltipBubble
                        visible: graphMouseArea.tooltipVisible
                        x: Math.min(graphMouseArea.tooltipX + 12, graphContainer.width - width - 8)
                        y: Math.max(graphMouseArea.tooltipY - height - 8, 4)
                        width: tooltipContent.implicitWidth + 16
                        height: tooltipContent.implicitHeight + 12
                        radius: 6
                        color: Qt.rgba(0, 0, 0, 0.85)
                        border.color: colors.accent || "#06b6d4"
                        border.width: 1
                        z: 10

                        Text {
                            id: tooltipContent
                            anchors.centerIn: parent
                            text: graphMouseArea.tooltipText
                            color: "#ffffff"
                            font.pixelSize: 12
                            font.family: "Consolas"
                        }
                    }

                    // ── Crosshair dot at nearest point ──
                    Rectangle {
                        visible: graphMouseArea.tooltipVisible
                        width: 8; height: 8; radius: 4
                        x: graphMouseArea.tooltipX - 4
                        y: graphMouseArea.tooltipY - 4
                        color: colors.accent || "#06b6d4"
                        border.color: "#ffffff"
                        border.width: 1.5
                        z: 10
                    }

                    // ═══════════════════════════════════════
                    //  VERTICAL AREAS OF INTEREST
                    // ═══════════════════════════════════════
                    Repeater {
                        model: vAreasModel
                        delegate: Item {
                            id: vAreaDelegate
                            anchors.fill: panelGraphImage
                            z: 3
                            visible: !isNaN(panel.zoomXMin)

                            property real px1: panel.dataToPixelX(model.x1)
                            property real px2: panel.dataToPixelX(model.x2)

                            // Filled area between the two lines
                            Rectangle {
                                x: Math.min(vAreaDelegate.px1, vAreaDelegate.px2)
                                y: panelGraphImage.plotTop * panelGraphImage.height
                                width: Math.abs(vAreaDelegate.px2 - vAreaDelegate.px1)
                                height: (panelGraphImage.plotBottom - panelGraphImage.plotTop) * panelGraphImage.height
                                color: model.acolor
                                opacity: 0.12
                            }

                            // Left edge
                            Rectangle {
                                id: vAreaLeft
                                x: vAreaDelegate.px1 - 1
                                y: panelGraphImage.plotTop * panelGraphImage.height
                                width: 2
                                height: (panelGraphImage.plotBottom - panelGraphImage.plotTop) * panelGraphImage.height
                                color: model.acolor
                                opacity: 0.45

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.SizeHorCursor
                                    drag.target: parent
                                    drag.axis: Drag.XAxis
                                    drag.minimumX: panelGraphImage.plotLeft * panelGraphImage.width - 1
                                    drag.maximumX: panelGraphImage.plotRight * panelGraphImage.width - 1
                                    onPositionChanged: {
                                        var newDataX = panel.pixelToDataX(vAreaLeft.x + 1)
                                        vAreasModel.setProperty(model.index, "x1", newDataX)
                                    }
                                }
                            }

                            // Right edge
                            Rectangle {
                                id: vAreaRight
                                x: vAreaDelegate.px2 - 1
                                y: panelGraphImage.plotTop * panelGraphImage.height
                                width: 2
                                height: (panelGraphImage.plotBottom - panelGraphImage.plotTop) * panelGraphImage.height
                                color: model.acolor
                                opacity: 0.45

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.SizeHorCursor
                                    drag.target: parent
                                    drag.axis: Drag.XAxis
                                    drag.minimumX: panelGraphImage.plotLeft * panelGraphImage.width - 1
                                    drag.maximumX: panelGraphImage.plotRight * panelGraphImage.width - 1
                                    onPositionChanged: {
                                        var newDataX = panel.pixelToDataX(vAreaRight.x + 1)
                                        vAreasModel.setProperty(model.index, "x2", newDataX)
                                    }
                                }
                            }

                            // Delete button (top-right of area)
                            Rectangle {
                                x: Math.max(vAreaDelegate.px1, vAreaDelegate.px2) + 2
                                y: panelGraphImage.plotTop * panelGraphImage.height
                                width: 16; height: 16; radius: 8
                                color: model.acolor
                                opacity: 0.65
                                visible: graphMouseArea.containsMouse
                                z: 12

                                Text { anchors.centerIn: parent; text: "×"; color: "#fff"; font.pixelSize: 12; font.bold: true }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: vAreasModel.remove(model.index)
                                }
                            }
                        }
                    }

                    // ═══════════════════════════════════════
                    //  HORIZONTAL AREAS OF INTEREST
                    // ═══════════════════════════════════════
                    Repeater {
                        model: hAreasModel
                        delegate: Item {
                            id: hAreaDelegate
                            anchors.fill: panelGraphImage
                            z: 3
                            visible: !isNaN(panel.zoomYMin)

                            property real py1: panel.dataToPixelY(model.y1)
                            property real py2: panel.dataToPixelY(model.y2)

                            // Filled area between the two lines
                            Rectangle {
                                x: panelGraphImage.plotLeft * panelGraphImage.width
                                y: Math.min(hAreaDelegate.py1, hAreaDelegate.py2)
                                width: (panelGraphImage.plotRight - panelGraphImage.plotLeft) * panelGraphImage.width
                                height: Math.abs(hAreaDelegate.py2 - hAreaDelegate.py1)
                                color: model.acolor
                                opacity: 0.12
                            }

                            // Top edge
                            Rectangle {
                                id: hAreaTop
                                x: panelGraphImage.plotLeft * panelGraphImage.width
                                y: hAreaDelegate.py1 - 1
                                width: (panelGraphImage.plotRight - panelGraphImage.plotLeft) * panelGraphImage.width
                                height: 2
                                color: model.acolor
                                opacity: 0.45

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.SizeVerCursor
                                    drag.target: parent
                                    drag.axis: Drag.YAxis
                                    drag.minimumY: panelGraphImage.plotTop * panelGraphImage.height - 1
                                    drag.maximumY: panelGraphImage.plotBottom * panelGraphImage.height - 1
                                    onPositionChanged: {
                                        var newDataY = panel.pixelToDataY(hAreaTop.y + 1)
                                        hAreasModel.setProperty(model.index, "y1", newDataY)
                                    }
                                }
                            }

                            // Bottom edge
                            Rectangle {
                                id: hAreaBottom
                                x: panelGraphImage.plotLeft * panelGraphImage.width
                                y: hAreaDelegate.py2 - 1
                                width: (panelGraphImage.plotRight - panelGraphImage.plotLeft) * panelGraphImage.width
                                height: 2
                                color: model.acolor
                                opacity: 0.45

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.SizeVerCursor
                                    drag.target: parent
                                    drag.axis: Drag.YAxis
                                    drag.minimumY: panelGraphImage.plotTop * panelGraphImage.height - 1
                                    drag.maximumY: panelGraphImage.plotBottom * panelGraphImage.height - 1
                                    onPositionChanged: {
                                        var newDataY = panel.pixelToDataY(hAreaBottom.y + 1)
                                        hAreasModel.setProperty(model.index, "y2", newDataY)
                                    }
                                }
                            }

                            // Delete button
                            Rectangle {
                                x: panelGraphImage.plotRight * panelGraphImage.width + 2
                                y: Math.min(hAreaDelegate.py1, hAreaDelegate.py2)
                                width: 16; height: 16; radius: 8
                                color: model.acolor
                                opacity: 0.65
                                visible: graphMouseArea.containsMouse
                                z: 12

                                Text { anchors.centerIn: parent; text: "×"; color: "#fff"; font.pixelSize: 12; font.bold: true }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: hAreasModel.remove(model.index)
                                }
                            }
                        }
                    }

                    // ═══════════════════════════════════════
                    //  VERTICAL MARKERS (draggable lines)
                    // ═══════════════════════════════════════
                    Repeater {
                        model: markersModel
                        delegate: Item {
                            id: markerDelegate
                            anchors.fill: panelGraphImage
                            z: 4
                            visible: !isNaN(panel.zoomXMin)

                            property real px: panel.dataToPixelX(model.dataX)
                            property string markerLabel: ""

                            // Update label when position changes
                            function updateLabel() {
                                if (!graphWidgetProvider || panel.graphId === "") return
                                var res = graphWidgetProvider.getYAtX(panel.graphId, model.dataX)
                                if (res !== "") {
                                    var pt = JSON.parse(res)
                                    markerLabel = "X: " + pt.x + "  Y: " + pt.y
                                }
                            }
                            Component.onCompleted: updateLabel()

                            // Vertical line
                            Rectangle {
                                id: markerLine
                                x: markerDelegate.px - 1.5
                                y: panelGraphImage.plotTop * panelGraphImage.height
                                width: 3
                                height: (panelGraphImage.plotBottom - panelGraphImage.plotTop) * panelGraphImage.height
                                color: model.mcolor
                                opacity: 0.9

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    cursorShape: Qt.SizeHorCursor
                                    drag.target: parent
                                    drag.axis: Drag.XAxis
                                    drag.minimumX: panelGraphImage.plotLeft * panelGraphImage.width - 1.5
                                    drag.maximumX: panelGraphImage.plotRight * panelGraphImage.width - 1.5
                                    onPositionChanged: {
                                        var newDataX = panel.pixelToDataX(markerLine.x + 1.5)
                                        markersModel.setProperty(model.index, "dataX", newDataX)
                                        markerDelegate.updateLabel()
                                    }
                                }
                            }

                            // Top diamond handle
                            Rectangle {
                                x: markerDelegate.px - 6
                                y: panelGraphImage.plotTop * panelGraphImage.height - 8
                                width: 12; height: 12
                                rotation: 45
                                color: model.mcolor
                            }

                            // Label bubble
                            Rectangle {
                                x: Math.min(markerDelegate.px + 8, panelGraphImage.width - width - 4)
                                y: panelGraphImage.plotTop * panelGraphImage.height + 4
                                width: markerLabelText.implicitWidth + 12
                                height: markerLabelText.implicitHeight + 8
                                radius: 4
                                color: Qt.rgba(0, 0, 0, 0.8)
                                border.color: model.mcolor
                                border.width: 1

                                Text {
                                    id: markerLabelText
                                    anchors.centerIn: parent
                                    text: markerDelegate.markerLabel
                                    color: "#ffffff"
                                    font.pixelSize: 11
                                    font.family: "Consolas"
                                }
                            }

                            // Delete button
                            Rectangle {
                                x: markerDelegate.px - 8
                                y: panelGraphImage.plotTop * panelGraphImage.height - 24
                                width: 16; height: 16; radius: 8
                                color: model.mcolor
                                visible: graphMouseArea.containsMouse
                                z: 12

                                Text { anchors.centerIn: parent; text: "×"; color: "#fff"; font.pixelSize: 12; font.bold: true }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: markersModel.remove(model.index)
                                }
                            }
                        }
                    }

                    // ── Zoom hint bar ──
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottomMargin: 4
                        width: zoomHintText.implicitWidth + 16
                        height: 20
                        radius: 4
                        color: Qt.rgba(0, 0, 0, 0.45)
                        visible: graphMouseArea.containsMouse && !panelErrorBg.visible
                        z: 5

                        Text {
                            id: zoomHintText
                            anchors.centerIn: parent
                            text: tr("zoom_hint")
                            color: Qt.rgba(1, 1, 1, 0.7)
                            font.pixelSize: 10
                        }
                    }

                    // Error overlay
                    Rectangle {
                        id: panelErrorBg
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottomMargin: 8
                        width: panelErrorRow.implicitWidth + 20
                        height: panelErrorRow.implicitHeight + 12
                        radius: 6
                        color: Qt.rgba(0,0,0,0.6)
                        visible: false

                        Row {
                            id: panelErrorRow
                            anchors.centerIn: parent
                            spacing: 6

                            Image {
                                source: iconSource("fa5s.exclamation-triangle", colors.danger || "#ef4444", 12)
                                sourceSize: Qt.size(12, 12)
                                smooth: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                id: panelErrorText
                                color: colors.danger || "#ef4444"
                                font.pixelSize: 12
                            }
                        }
                    }

                    Connections {
                        target: themeManager
                        function onThemeChanged() { panelGraphImage.reload() }
                    }
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  SETTINGS DRAWER
    // ═══════════════════════════════════════════
    Drawer {
        id: settingsDrawer
        width: 380
        height: root.height
        edge: Qt.LeftEdge

        background: Rectangle {
            color: colors.surface || "#282840"
            Rectangle {
                width: 1
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                color: colors.border || "#334155"
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 24

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Image {
                    source: iconSource("fa5s.cog", colors.text || "#e2e8f0", 26)
                    sourceSize: Qt.size(26, 26)
                    smooth: true
                }

                Text {
                    text: tr("settings")
                    color: colors.text || "#e2e8f0"
                    font.pixelSize: 22
                    font.bold: true
                    Layout.fillWidth: true
                }

                Rectangle {
                    width: 36; height: 36
                    radius: 8
                    color: closeSettArea.containsMouse ? (colors.hover || "#334155") : "transparent"
                    Behavior on color { ColorAnimation { duration: 150 } }

                    Image {
                        anchors.centerIn: parent
                        source: iconSource("fa5s.times", colors.text || "#e2e8f0", 16)
                        sourceSize: Qt.size(16, 16)
                        smooth: true
                    }

                    MouseArea {
                        id: closeSettArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: settingsDrawer.close()
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: colors.border || "#334155" }

            // ── Theme ──
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12

                Row {
                    spacing: 8
                    Image {
                        source: iconSource("fa5s.palette", colors.textSecondary || "#94a3b8", 14)
                        sourceSize: Qt.size(14, 14)
                        smooth: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: tr("theme")
                        color: colors.textSecondary || "#94a3b8"
                        font.pixelSize: 12
                        font.bold: true
                        font.capitalization: Font.AllUppercase
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true
                        height: 48; radius: 10
                        color: themeManager && themeManager.isDark() ? (colors.primary || "#7c3aed") : (colors.hover || "#334155")
                        Behavior on color { ColorAnimation { duration: 200 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            Image {
                                source: iconSource("fa5s.moon", themeManager && themeManager.isDark() ? "#ffffff" : (colors.text || "#e2e8f0"), 16)
                                sourceSize: Qt.size(16, 16); smooth: true
                            }
                            Text {
                                text: tr("dark_mode")
                                color: themeManager && themeManager.isDark() ? "#ffffff" : (colors.text || "#e2e8f0")
                                font.pixelSize: 13
                                font.weight: themeManager && themeManager.isDark() ? Font.Bold : Font.Normal
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsManager.setTheme("dark")
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 48; radius: 10
                        color: themeManager && !themeManager.isDark() ? (colors.primary || "#7c3aed") : (colors.hover || "#334155")
                        Behavior on color { ColorAnimation { duration: 200 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            Image {
                                source: iconSource("fa5s.sun", themeManager && !themeManager.isDark() ? "#ffffff" : (colors.text || "#e2e8f0"), 16)
                                sourceSize: Qt.size(16, 16); smooth: true
                            }
                            Text {
                                text: tr("light_mode")
                                color: themeManager && !themeManager.isDark() ? "#ffffff" : (colors.text || "#e2e8f0")
                                font.pixelSize: 13
                                font.weight: themeManager && !themeManager.isDark() ? Font.Bold : Font.Normal
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsManager.setTheme("light")
                        }
                    }
                }
            }

            // ── Language ──
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12

                Row {
                    spacing: 8
                    Image {
                        source: iconSource("fa5s.language", colors.textSecondary || "#94a3b8", 14)
                        sourceSize: Qt.size(14, 14); smooth: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: tr("language")
                        color: colors.textSecondary || "#94a3b8"
                        font.pixelSize: 12; font.bold: true
                        font.capitalization: Font.AllUppercase
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true
                        height: 48; radius: 10
                        color: currentLang === "es" ? (colors.primary || "#7c3aed") : (colors.hover || "#334155")
                        Behavior on color { ColorAnimation { duration: 200 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            Image {
                                source: iconSource("fa5s.flag", currentLang === "es" ? "#ffffff" : (colors.text || "#e2e8f0"), 14)
                                sourceSize: Qt.size(14, 14); smooth: true
                            }
                            Text {
                                text: tr("spanish")
                                color: currentLang === "es" ? "#ffffff" : (colors.text || "#e2e8f0")
                                font.pixelSize: 13
                                font.weight: currentLang === "es" ? Font.Bold : Font.Normal
                            }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: translationManager.setLanguage("es")
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 48; radius: 10
                        color: currentLang === "en" ? (colors.primary || "#7c3aed") : (colors.hover || "#334155")
                        Behavior on color { ColorAnimation { duration: 200 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            Image {
                                source: iconSource("fa5s.globe", currentLang === "en" ? "#ffffff" : (colors.text || "#e2e8f0"), 14)
                                sourceSize: Qt.size(14, 14); smooth: true
                            }
                            Text {
                                text: tr("english")
                                color: currentLang === "en" ? "#ffffff" : (colors.text || "#e2e8f0")
                                font.pixelSize: 13
                                font.weight: currentLang === "en" ? Font.Bold : Font.Normal
                            }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: translationManager.setLanguage("en")
                        }
                    }
                }
            }

            // ── Accent Color ──
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12

                Row {
                    spacing: 8
                    Image {
                        source: iconSource("fa5s.tint", colors.textSecondary || "#94a3b8", 14)
                        sourceSize: Qt.size(14, 14); smooth: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: tr("accent_color")
                        color: colors.textSecondary || "#94a3b8"
                        font.pixelSize: 12; font.bold: true
                        font.capitalization: Font.AllUppercase
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 4
                    rowSpacing: 10
                    columnSpacing: 10

                    Repeater {
                        model: [
                            { c: "#7c3aed", n: "Violeta" },
                            { c: "#6366f1", n: "Índigo" },
                            { c: "#3b82f6", n: "Azul" },
                            { c: "#06b6d4", n: "Cyan" },
                            { c: "#10b981", n: "Verde" },
                            { c: "#f59e0b", n: "Naranja" },
                            { c: "#ef4444", n: "Rojo" },
                            { c: "#ec4899", n: "Rosa" }
                        ]

                        Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            height: 42; radius: 10
                            color: modelData.c
                            border.color: colors.primary === modelData.c ? "#ffffff" : "transparent"
                            border.width: colors.primary === modelData.c ? 3 : 0
                            opacity: accentSwatchArea.containsMouse ? 0.85 : 1.0

                            Behavior on border.width { NumberAnimation { duration: 150 } }
                            Behavior on opacity { NumberAnimation { duration: 100 } }

                            // Check mark if selected
                            Image {
                                anchors.centerIn: parent
                                source: iconSource("fa5s.check", "#ffffff", 14)
                                sourceSize: Qt.size(14, 14); smooth: true
                                visible: colors.primary === parent.modelData.c
                            }

                            MouseArea {
                                id: accentSwatchArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: settingsManager.setAccentColor(parent.modelData.c)
                            }

                            ToolTip {
                                visible: accentSwatchArea.containsMouse
                                text: parent.modelData.n
                                delay: 400
                            }
                        }
                    }
                }
            }

            Item { Layout.fillHeight: true }
        }
    }

    // ═══════════════════════════════════════════
    //  ADD GRAPH DIALOG
    // ═══════════════════════════════════════════
    Dialog {
        id: addGraphDialog
        title: tr("add_graph")
        anchors.centerIn: parent
        width: 420
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel

        background: Rectangle {
            color: colors.surface || "#282840"
            radius: 16
            border.color: colors.border || "#334155"
            border.width: 1
        }

        header: Rectangle {
            color: "transparent"
            height: 56
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 10

                Image {
                    source: iconSource("fa5s.plus-circle", colors.accent || "#06b6d4", 22)
                    sourceSize: Qt.size(22, 22); smooth: true
                }
                Text {
                    text: tr("add_graph")
                    color: colors.text || "#e2e8f0"
                    font.pixelSize: 18; font.bold: true
                    Layout.fillWidth: true
                }
            }
        }

        contentItem: ColumnLayout {
            spacing: 16

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Row {
                    spacing: 6
                    Image {
                        source: iconSource("fa5s.tag", colors.textSecondary || "#94a3b8", 12)
                        sourceSize: Qt.size(12, 12); smooth: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: tr("graph_name")
                        color: colors.textSecondary || "#94a3b8"
                        font.pixelSize: 12
                    }
                }
                TextField {
                    id: graphNameField
                    Layout.fillWidth: true
                    placeholderText: (tr("graph_name")) + "..."
                    color: colors.text || "#e2e8f0"
                    font.pixelSize: 14
                    background: Rectangle {
                        radius: 8
                        color: colors.background || "#1e1e2e"
                        border.color: graphNameField.activeFocus ? (colors.primary || "#7c3aed") : (colors.border || "#334155")
                        border.width: graphNameField.activeFocus ? 2 : 1
                        Behavior on border.color { ColorAnimation { duration: 150 } }
                    }
                    padding: 12
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Row {
                    spacing: 6
                    Image {
                        source: iconSource("fa5s.file-alt", colors.textSecondary || "#94a3b8", 12)
                        sourceSize: Qt.size(12, 12); smooth: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: tr("log_file")
                        color: colors.textSecondary || "#94a3b8"
                        font.pixelSize: 12
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    TextField {
                        id: logFileField
                        Layout.fillWidth: true
                        readOnly: true
                        placeholderText: (tr("select_log")) + "..."
                        color: colors.text || "#e2e8f0"
                        font.pixelSize: 13
                        background: Rectangle {
                            radius: 8
                            color: colors.background || "#1e1e2e"
                            border.color: colors.border || "#334155"
                        }
                        padding: 12
                    }
                    Rectangle {
                        width: 48; height: 44; radius: 8
                        color: browseArea.containsMouse ? (colors.primary || "#7c3aed") : (colors.hover || "#334155")
                        Behavior on color { ColorAnimation { duration: 150 } }
                        Image {
                            anchors.centerIn: parent
                            source: iconSource("fa5s.folder-open", browseArea.containsMouse ? "#ffffff" : (colors.text || "#e2e8f0"), 18)
                            sourceSize: Qt.size(18, 18); smooth: true
                        }
                        MouseArea {
                            id: browseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: fileDialog.open()
                        }
                    }
                }
            }
        }

        onAccepted: {
            var name = graphNameField.text.trim()
            var logFile = logFileField.text.trim()
            if (name && logFile) {
                var gid
                if (selectedColumn >= 0) {
                    gid = graphManager.addGraphWithColumn(name, logFile, selectedColumn)
                } else {
                    gid = graphManager.addGraph(name, logFile)
                }
                setSelection(gid)
            }
            graphNameField.text = ""
            logFileField.text = ""
            selectedColumn = -1
        }

        onRejected: {
            graphNameField.text = ""
            logFileField.text = ""
        }
    }

    FileDialog {
        id: fileDialog
        title: tr("select_log")
        nameFilters: ["Log files (*.log *.csv *.txt)", "All files (*)"]
        currentFolder: graphManager ? ("file:///" + graphManager.logsDirectory()) : ""
        onAccepted: {
            var path = selectedFile.toString()
            if (Qt.platform.os === "windows") {
                path = path.replace("file:///", "")
            } else {
                path = path.replace("file://", "")
            }
            var decodedPath = decodeURIComponent(path)
            logFileField.text = decodedPath

            // Check if multi-column instrument CSV
            selectedColumn = -1
            if (graphManager) {
                var cols = graphManager.getLogColumns(decodedPath)
                if (cols.length > 0) {
                    pendingColumns = cols
                    columnSelectorModel.clear()
                    for (var i = 0; i < cols.length; i++) {
                        var label = cols[i].name
                        if (cols[i].unit) label += " (" + cols[i].unit + ")"
                        columnSelectorModel.append({ colIndex: cols[i].index, colName: cols[i].name, colUnit: cols[i].unit, colLabel: label })
                    }
                    columnSelectorDialog.open()
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  COLUMN SELECTOR DIALOG (multi-column CSV)
    // ═══════════════════════════════════════════
    ListModel { id: columnSelectorModel }

    Dialog {
        id: columnSelectorDialog
        title: tr("select_column")
        anchors.centerIn: parent
        width: 420
        modal: true
        standardButtons: Dialog.Cancel

        background: Rectangle {
            color: colors.surface || "#282840"
            radius: 16
            border.color: colors.border || "#334155"
            border.width: 1
        }

        header: Rectangle {
            color: "transparent"
            height: 56
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20; anchors.rightMargin: 20
                spacing: 10
                Image {
                    source: iconSource("fa5s.columns", colors.accent || "#06b6d4", 20)
                    sourceSize: Qt.size(20, 20); smooth: true
                }
                Text {
                    text: tr("select_column")
                    color: colors.text || "#e2e8f0"
                    font.pixelSize: 17; font.bold: true
                    Layout.fillWidth: true
                }
            }
        }

        contentItem: ColumnLayout {
            spacing: 8

            Text {
                text: tr("select_column_hint")
                color: colors.textSecondary || "#94a3b8"
                font.pixelSize: 12
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(columnListView.contentHeight + 4, 300)
                radius: 10
                color: colors.background || "#1e1e2e"
                clip: true

                ListView {
                    id: columnListView
                    anchors.fill: parent
                    anchors.margins: 2
                    model: columnSelectorModel
                    spacing: 2

                    delegate: Rectangle {
                        width: columnListView.width
                        height: 42
                        radius: 8
                        color: colMouseArea.containsMouse ? (colors.hover || "#334155") : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12; anchors.rightMargin: 12
                            spacing: 8
                            Text {
                                text: model.colName
                                color: colors.text || "#e2e8f0"
                                font.pixelSize: 14
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Rectangle {
                                visible: model.colUnit !== ""
                                width: unitLabel.implicitWidth + 12
                                height: 22
                                radius: 6
                                color: (colors.primary || "#7c3aed") + "30"
                                Text {
                                    id: unitLabel
                                    anchors.centerIn: parent
                                    text: model.colUnit
                                    color: colors.primary || "#7c3aed"
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }
                        }

                        MouseArea {
                            id: colMouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                selectedColumn = model.colIndex
                                // Auto-fill name field if empty
                                if (graphNameField.text.trim() === "") {
                                    var label = model.colName
                                    if (model.colUnit) label += " (" + model.colUnit + ")"
                                    graphNameField.text = label
                                }
                                columnSelectorDialog.close()
                            }
                        }
                    }

                    ScrollBar.vertical: ScrollBar {
                        policy: columnListView.contentHeight > columnListView.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                        contentItem: Rectangle {
                            implicitWidth: 4; radius: 2
                            color: colors.textSecondary || "#94a3b8"
                            opacity: 0.5
                        }
                    }
                }
            }
        }

        onRejected: {
            selectedColumn = -1
        }
    }

    // ═══════════════════════════════════════════
    //  SAVE PNG DIALOG
    // ═══════════════════════════════════════════
    FileDialog {
        id: savePngDialog
        title: tr("save_as_png")
        fileMode: FileDialog.SaveFile
        nameFilters: ["PNG images (*.png)"]
        currentFolder: graphManager ? ("file:///" + graphManager.logsDirectory()) : ""
        onAccepted: {
            var path = selectedFile.toString()
            if (Qt.platform.os === "windows") path = path.replace("file:///", "")
            else path = path.replace("file://", "")
            path = decodeURIComponent(path)
            if (graphWidgetProvider && contextMenuGraphId) {
                var meta = graphManager.getGraphMeta(contextMenuGraphId)
                var err = graphWidgetProvider.exportGraphPng(
                    contextMenuGraphId, path,
                    colors.graphBg || "#0f172a",
                    colors.graphGrid || "#1e293b",
                    colors.accent || "#06b6d4",
                    colors.text || "#e2e8f0",
                    meta.name || ""
                )
                if (err === "") {
                    toastText.text = tr("saved_ok")
                    toastPopup.open()
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  SAVE CSV DIALOG
    // ═══════════════════════════════════════════
    FileDialog {
        id: saveCsvDialog
        title: tr("save_as_csv")
        fileMode: FileDialog.SaveFile
        nameFilters: ["CSV files (*.csv)"]
        currentFolder: graphManager ? ("file:///" + graphManager.logsDirectory()) : ""
        onAccepted: {
            var path = selectedFile.toString()
            if (Qt.platform.os === "windows") path = path.replace("file:///", "")
            else path = path.replace("file://", "")
            path = decodeURIComponent(path)
            if (graphWidgetProvider && contextMenuGraphId) {
                var err = graphWidgetProvider.exportGraphCsv(contextMenuGraphId, path)
                if (err === "") {
                    toastText.text = tr("saved_ok")
                    toastPopup.open()
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  STATISTICS DIALOG
    // ═══════════════════════════════════════════
    Dialog {
        id: statsDialog
        title: tr("stats_title")
        anchors.centerIn: parent
        width: 340
        modal: true
        standardButtons: Dialog.Ok

        background: Rectangle {
            color: colors.surface || "#282840"
            radius: 16
            border.color: colors.border || "#334155"
            border.width: 1
        }

        header: Rectangle {
            color: "transparent"
            height: 52
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20; anchors.rightMargin: 20
                spacing: 10
                Image {
                    source: iconSource("fa5s.chart-pie", colors.accent || "#06b6d4", 20)
                    sourceSize: Qt.size(20, 20); smooth: true
                }
                Text {
                    id: statsDialogTitle
                    color: colors.text || "#e2e8f0"
                    font.pixelSize: 17; font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }

        contentItem: ColumnLayout {
            spacing: 8
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(statsDialogBody.implicitHeight + 24, 400)
                radius: 10
                color: colors.background || "#1e1e2e"
                clip: true

                Flickable {
                    id: statsFlickable
                    anchors.fill: parent
                    anchors.margins: 12
                    contentWidth: width
                    contentHeight: statsDialogBody.implicitHeight
                    flickableDirection: Flickable.VerticalFlick
                    boundsBehavior: Flickable.StopAtBounds

                    Text {
                        id: statsDialogBody
                        width: statsFlickable.width
                        color: colors.text || "#e2e8f0"
                        font.pixelSize: 14
                        font.family: "Consolas"
                        wrapMode: Text.WordWrap
                    }

                    ScrollBar.vertical: ScrollBar {
                        policy: statsFlickable.contentHeight > statsFlickable.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                        contentItem: Rectangle {
                            implicitWidth: 4
                            radius: 2
                            color: colors.textSecondary || "#94a3b8"
                            opacity: 0.5
                        }
                    }
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  RENAME GRAPH DIALOG
    // ═══════════════════════════════════════════
    Dialog {
        id: renameDialog
        title: tr("rename_graph")
        anchors.centerIn: parent
        width: 380
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel

        background: Rectangle {
            color: colors.surface || "#282840"
            radius: 16
            border.color: colors.border || "#334155"
            border.width: 1
        }

        header: Rectangle {
            color: "transparent"
            height: 52
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20; anchors.rightMargin: 20
                spacing: 10
                Image {
                    source: iconSource("fa5s.pen", colors.accent || "#06b6d4", 20)
                    sourceSize: Qt.size(20, 20); smooth: true
                }
                Text {
                    text: tr("rename_graph")
                    color: colors.text || "#e2e8f0"
                    font.pixelSize: 17; font.bold: true
                    Layout.fillWidth: true
                }
            }
        }

        contentItem: ColumnLayout {
            spacing: 12
            Text {
                text: tr("new_name")
                color: colors.textSecondary || "#94a3b8"
                font.pixelSize: 12
            }
            TextField {
                id: renameField
                Layout.fillWidth: true
                color: colors.text || "#e2e8f0"
                font.pixelSize: 14
                background: Rectangle {
                    radius: 8
                    color: colors.background || "#1e1e2e"
                    border.color: renameField.activeFocus ? (colors.primary || "#7c3aed") : (colors.border || "#334155")
                    border.width: renameField.activeFocus ? 2 : 1
                    Behavior on border.color { ColorAnimation { duration: 150 } }
                }
                padding: 12
                onAccepted: renameDialog.accept()
            }
        }

        onAccepted: {
            var name = renameField.text.trim()
            if (name && renameGraphId) {
                graphManager.renameGraph(renameGraphId, name)
                refreshSidebar()
            }
        }
    }

    // ═══════════════════════════════════════════
    //  TOAST NOTIFICATION
    // ═══════════════════════════════════════════
    Popup {
        id: toastPopup
        x: (root.width - width) / 2
        y: root.height - 80
        width: toastRow.implicitWidth + 32
        height: toastRow.implicitHeight + 20
        modal: false
        closePolicy: Popup.CloseOnPressOutside

        background: Rectangle {
            color: colors.primary || "#7c3aed"
            radius: 10
            opacity: 0.95
        }

        contentItem: Row {
            id: toastRow
            spacing: 8
            anchors.centerIn: parent
            Image {
                source: iconSource("fa5s.check-circle", "#ffffff", 16)
                sourceSize: Qt.size(16, 16); smooth: true
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                id: toastText
                color: "#ffffff"
                font.pixelSize: 14
                font.bold: true
            }
        }

        Timer {
            running: toastPopup.visible
            interval: 2000
            onTriggered: toastPopup.close()
        }
    }
}
