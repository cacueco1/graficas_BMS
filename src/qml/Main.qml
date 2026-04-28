import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import QtQuick.Dialogs
import "components" as Components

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
    property int chart1553PngScale: 1          // scale factor for 1553 PNG export
    property var chart1553Canvas: null            // reference to the Canvas for 1553 PNG export
    property string renameGraphId: ""       // tracks which graph is being renamed
    property int renameVersion: 0              // bump to force graph title refresh after rename
    property var selectedColumns: []          // selected column indices for multi-col CSV
    property var pendingColumns: []          // columns detected in multi-col CSV

    // ── Zoom sync across panels ──
    property bool zoomSyncEnabled: false
    property real syncZoomXMin: NaN
    property real syncZoomXMax: NaN
    property string _syncSourcePanel: ""   // graphId of panel that triggered sync

    // ── Timeline multi-graph signal ──
    signal timelineAdd(string gid, string mode)

    function broadcastZoomX(sourceGraphId, xMin, xMax) {
        if (!zoomSyncEnabled || selectedGraphIds.length < 2) return
        _syncSourcePanel = sourceGraphId
        syncZoomXMin = xMin
        syncZoomXMax = xMax
        _syncSourcePanel = ""
    }

    // ── Layout settings ──
    property string split2Layout: settingsManager ? settingsManager.getSplit2Layout() : "side"
    property string split3Layout: settingsManager ? settingsManager.getSplit3Layout() : "2top1bottom"
    property string split4Layout: settingsManager ? settingsManager.getSplit4Layout() : "grid"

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
    Connections {
        target: settingsManager
        function onLayoutChanged() {
            split2Layout = settingsManager.getSplit2Layout()
            split3Layout = settingsManager.getSplit3Layout()
            split4Layout = settingsManager.getSplit4Layout()
        }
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
                                // AltGr on Windows = Ctrl+Alt
                                var isAltGr = (mouse.modifiers & Qt.ControlModifier) && (mouse.modifiers & Qt.AltModifier)
                                var isAlt = !isAltGr && (mouse.modifiers & Qt.AltModifier)
                                if (isAlt && focusedGraphId !== "" && focusedGraphId !== model.id) {
                                    root.timelineAdd(model.id, "gaps")
                                } else if (isAltGr && focusedGraphId !== "" && focusedGraphId !== model.id) {
                                    root.timelineAdd(model.id, "consecutive")
                                } else if (mouse.modifiers & Qt.ControlModifier) {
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

                // ── Separator ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: colors.border || "#334155"
                }

                // ── Com15 Análisis Button ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 56
                    color: com15Area.containsMouse ? (colors.hover || "#334155") : "transparent"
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
                                source: iconSource("fa5s.microchip", colors.accent || "#06b6d4", 18)
                                sourceSize: Qt.size(18, 18)
                                smooth: true
                            }
                        }

                        Text {
                            text: "Com15 análisis"
                            color: colors.text || "#e2e8f0"
                            font.pixelSize: 14
                            Layout.fillWidth: true
                            visible: sidebarExpanded
                            opacity: sidebarExpanded ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }
                    }

                    MouseArea {
                        id: com15Area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: com15StandalonePopup.open()
                    }
                }

                // ── Separator ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: colors.border || "#334155"
                }

                // ── Notes Button ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 56
                    color: notesArea.containsMouse ? (colors.hover || "#334155") : "transparent"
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
                                source: iconSource("fa5s.sticky-note", colors.text || "#e2e8f0", 18)
                                sourceSize: Qt.size(18, 18)
                                smooth: true
                            }
                        }

                        Text {
                            text: tr("notes")
                            color: colors.text || "#e2e8f0"
                            font.pixelSize: 14
                            Layout.fillWidth: true
                            visible: sidebarExpanded
                            opacity: sidebarExpanded ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }
                    }

                    MouseArea {
                        id: notesArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: notesDrawer.open()
                    }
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

            // ── Dynamic Graph Grid (configurable layout) ──
            Item {
                id: graphGridContainer
                anchors.fill: parent
                anchors.margins: 16
                visible: fullscreenGraphId === "" && selectedGraphIds.length > 0 && selectionVersion >= 0

                // Helper: compute {x, y, w, h} fractions for each graph slot
                function slotGeometry(count, idx) {
                    var g = 12  // gap in px
                    if (count <= 1) return { x: 0, y: 0, w: 1, h: 1 }

                    if (count === 2) {
                        if (split2Layout === "stacked")
                            return idx === 0
                                ? { x: 0, y: 0, w: 1, h: 0.5, gx: 0, gy: 0, gb: g/2 }
                                : { x: 0, y: 0.5, w: 1, h: 0.5, gx: 0, gy: g/2, gb: 0 }
                        // "side" (default)
                        return idx === 0
                            ? { x: 0, y: 0, w: 0.5, h: 1, gx: 0, gr: g/2 }
                            : { x: 0.5, y: 0, w: 0.5, h: 1, gx: g/2, gr: 0 }
                    }

                    if (count === 3) {
                        var l3 = split3Layout
                        if (l3 === "1top2bottom") {
                            if (idx === 0) return { x: 0, y: 0, w: 1, h: 0.5 }
                            return idx === 1
                                ? { x: 0, y: 0.5, w: 0.5, h: 0.5 }
                                : { x: 0.5, y: 0.5, w: 0.5, h: 0.5 }
                        }
                        if (l3 === "1left2right") {
                            if (idx === 0) return { x: 0, y: 0, w: 0.5, h: 1 }
                            return idx === 1
                                ? { x: 0.5, y: 0, w: 0.5, h: 0.5 }
                                : { x: 0.5, y: 0.5, w: 0.5, h: 0.5 }
                        }
                        if (l3 === "2left1right") {
                            if (idx === 2) return { x: 0.5, y: 0, w: 0.5, h: 1 }
                            return idx === 0
                                ? { x: 0, y: 0, w: 0.5, h: 0.5 }
                                : { x: 0, y: 0.5, w: 0.5, h: 0.5 }
                        }
                        if (l3 === "stacked") {
                            var h3 = 1/3
                            return { x: 0, y: idx * h3, w: 1, h: h3 }
                        }
                        // "2top1bottom" (default)
                        if (idx < 2)
                            return idx === 0
                                ? { x: 0, y: 0, w: 0.5, h: 0.5 }
                                : { x: 0.5, y: 0, w: 0.5, h: 0.5 }
                        return { x: 0, y: 0.5, w: 1, h: 0.5 }
                    }

                    // count === 4
                    var l4 = split4Layout
                    if (l4 === "stacked") {
                        return { x: 0, y: idx * 0.25, w: 1, h: 0.25 }
                    }
                    if (l4 === "1top3bottom") {
                        if (idx === 0) return { x: 0, y: 0, w: 1, h: 0.5 }
                        var ci = idx - 1
                        return { x: ci / 3, y: 0.5, w: 1/3, h: 0.5 }
                    }
                    // "grid" (default 2x2)
                    var row = Math.floor(idx / 2)
                    var col = idx % 2
                    return { x: col * 0.5, y: row * 0.5, w: 0.5, h: 0.5 }
                }

                Repeater {
                    id: graphPanelRepeater
                    model: selectedGraphIds

                    Loader {
                        required property string modelData
                        required property int index

                        property var geo: graphGridContainer.slotGeometry(selectedGraphIds.length, index)
                        property real gap: 12

                        // Margin logic: half-gap on edges touching neighbors
                        property real ml: geo.x > 0.01 ? gap/2 : 0
                        property real mr: (geo.x + geo.w) < 0.99 ? gap/2 : 0
                        property real mt: geo.y > 0.01 ? gap/2 : 0
                        property real mb: (geo.y + geo.h) < 0.99 ? gap/2 : 0

                        x: geo.x * parent.width + ml
                        y: geo.y * parent.height + mt
                        width: geo.w * parent.width - ml - mr
                        height: geo.h * parent.height - mt - mb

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
            property string graphType: "line" // line|scatter|line_dots|bar|area|step|moving_avg|trend|trend_linear
            property bool is1553: false        // true for 1553 bus monitor analysis view
            property bool isBms: false         // true for BMS COM14/COM15 analysis view
            property string comSubtype: ""     // "com14" | "com15" | ""
            property int bmsCurrentTab: 0      // 0=Graph, 1=BMS Dashboard
            property string bmsStandaloneFolder: ""  // when set, BMS runs without a loaded graph
            property bool bmsStandalone: bmsStandaloneFolder !== ""

            // ── Timeline mode (shared by 1553 and COM/CSV) ──
            property var panelTimelineIds: []
            property string panelTimelineMode: ""  // "", "gaps", "consecutive"
            property var analysisData: null    // cached 1553 analysis results
            property int hkIndex: -1           // current HK record navigator index
            property int hkCount: 0            // total HK records
            property var hkSnapshot: null       // current decoded HK snapshot info
            property var hkTimeSeries: null     // cached sparkline time-series data
            property var bitMapData: null       // cached bit-map layout for current HK record
            property bool bitMapStale: true      // flag: data needs refresh when panel opens
            property var batSnapshot: null       // current battery module snapshot
            property var batTimeSeries: null     // cached battery aggregate time-series
            property var batStats: null          // global battery session statistics
            ListModel { id: hkFieldsModel }

            function loadHKSnapshot(idx) {
                var s = graphManager.getHKSnapshot(graphId, idx)
                hkSnapshot = s
                hkFieldsModel.clear()
                var ff = s.fields || []
                for (var i = 0; i < ff.length; i++) {
                    hkFieldsModel.append(ff[i])
                }
                // Mark bit-map stale — only recompute when user opens a panel
                bitMapStale = true
                // Load battery snapshot for this HK position
                batSnapshot = graphManager.getBatSnapshot(graphId, idx)
                // Sync raw log viewer
                var ctx = graphManager.getRawLogContext(graphId, idx)
                bus1553Container.rawLogTotalLines = ctx.total_lines
                bus1553Container.rawLogTargetLine = ctx.record_line
            }

            // Axis unit labels (parsed from log header)
            property string xUnit: ""
            property string yUnit: ""
            property bool showUnits: true
            property int xAxisMode: 0   // 0=seconds, 1=timestamp
            property bool snapCrosshair: true  // true=snap to nearest point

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

            // Models: markers {dataX, color}
            ListModel { id: markersModel }
            ListModel { id: thresholdsModel }

            // Load saved thresholds when graph changes
            function loadThresholds() {
                thresholdsModel.clear()
                if (!graphManager || graphId === "") return
                var raw = graphManager.getGraphThresholds(graphId)
                try {
                    var arr = JSON.parse(raw)
                    for (var i = 0; i < arr.length; i++)
                        thresholdsModel.append(arr[i])
                } catch(e) {}
            }

            function saveThresholds() {
                var arr = []
                for (var i = 0; i < thresholdsModel.count; i++) {
                    var t = thresholdsModel.get(i)
                    arr.push({y: t.y, color: t.color, label: t.label, style: t.style})
                }
                graphManager.setGraphThresholds(graphId, JSON.stringify(arr))
            }

            function addThreshold() {
                if (isNaN(zoomYMin)) return
                var midY = (zoomYMin + zoomYMax) / 2
                thresholdsModel.append({y: midY, color: "#ef4444", label: "Límite", style: "warn"})
                saveThresholds()
            }

            function addMarker() {
                if (isNaN(zoomXMin)) return
                var midX = (zoomXMin + zoomXMax) / 2
                var c = markerColors[nextMarkerIdx % markerColors.length]
                nextMarkerIdx++
                markersModel.append({ dataX: midX, mcolor: c })
            }

            function clearAnnotations() {
                markersModel.clear()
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
                if (!rangeStr) return
                var r
                try { r = JSON.parse(rangeStr) } catch(e) { return }
                fullXMin = r.xmin; fullXMax = r.xmax
                fullYMin = r.ymin; fullYMax = r.ymax
                // If not zoomed, copy to zoom
                if (isNaN(zoomXMin)) {
                    zoomXMin = r.xmin; zoomXMax = r.xmax
                    zoomYMin = r.ymin; zoomYMax = r.ymax
                }
                loadThresholds()
            }

            function resetZoom() {
                zoomXMin = fullXMin; zoomXMax = fullXMax
                zoomYMin = fullYMin; zoomYMax = fullYMax
                panelGraphImage.refreshGraph()
            }

            // ── Zoom sync: listen for broadcast from other panels ──
            Connections {
                target: root
                function onSyncZoomXMinChanged() { panel.applySyncZoom() }
                function onSyncZoomXMaxChanged() { panel.applySyncZoom() }
            }
            function applySyncZoom() {
                if (!root.zoomSyncEnabled) return
                if (root._syncSourcePanel === graphId) return  // don't echo back
                if (root._syncSourcePanel === "") return       // not a real broadcast
                if (isNaN(root.syncZoomXMin) || isNaN(zoomXMin)) return
                zoomXMin = root.syncZoomXMin
                zoomXMax = root.syncZoomXMax
                panelGraphImage.refreshGraph()
            }

            // ── Panel-level timeline signal listener ──
            Connections {
                target: root
                function onTimelineAdd(gid, mode) {
                    if (panel.graphId !== focusedGraphId) return
                    if (panel.is1553) return  // 1553 handled by chartsView
                    // COM/CSV: manage timeline at panel level
                    var arr = panel.panelTimelineIds.slice()
                    if (arr.indexOf(gid) >= 0) return
                    if (arr.length === 0) arr.push(panel.graphId)
                    arr.push(gid)
                    panel.panelTimelineIds = arr
                    panel.panelTimelineMode = mode
                    genericTimeline.doPlot()
                }
            }

            onGraphIdChanged: {
                if (graphId !== "") {
                    // Reset timeline on graph switch
                    panelTimelineIds = []
                    panelTimelineMode = ""
                    var meta = graphManager.getGraphMeta(graphId)
                    is1553 = (meta.format === "1553")
                    comSubtype = meta.com_subtype || ""
                    isBms = (meta.format === "com" && (comSubtype === "com14" || comSubtype === "com15"))
                    if (is1553) {
                        analysisData = graphManager.analyze1553(graphId)
                        // Initialize HK navigator
                        hkCount = analysisData.hk_count || 0
                        if (hkCount > 0) {
                            hkIndex = hkCount - 1
                            loadHKSnapshot(hkIndex)
                            hkTimeSeries = graphManager.getHKTimeSeries(graphId, 500)
                            batTimeSeries = graphManager.getBatTimeSeries(graphId, 200)
                            batStats = graphManager.getBatStats(graphId)
                        } else {
                            hkIndex = -1
                            hkSnapshot = null
                            hkFieldsModel.clear()
                            hkTimeSeries = null
                        }
                    } else {
                        zoomXMin = NaN; zoomXMax = NaN
                        zoomYMin = NaN; zoomYMax = NaN
                        var units = graphManager.getGraphUnits(graphId)
                        xUnit = units.x_unit || ""
                        yUnit = units.y_unit || ""
                        initDataRange()
                        panelGraphImage.reload()
                    }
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
                    text: "Exportar todo decodificado (CSV)"
                    onTriggered: {
                        contextMenuGraphId = panel.graphId
                        saveAllCsvDialog.open()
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
                    text: "Resumen todos los parámetros"
                    onTriggered: {
                        allStatsDialog.loadStats(panel.graphId)
                        allStatsDialog.open()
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
                    visible: selectedGraphIds.length > 1
                    height: visible ? implicitHeight : 0
                    text: root.zoomSyncEnabled ? "🔗 Sync Zoom X (activado)" : "🔗 Sync Zoom X"
                    onTriggered: root.zoomSyncEnabled = !root.zoomSyncEnabled
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: root.zoomSyncEnabled ? (colors.accent || "#06b6d4") : (colors.text || "#e2e8f0"); font.pixelSize: 13; leftPadding: 8 }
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
                    text: panel.xAxisMode === 0 ? "Eje X \u2192 Timestamp" : "Eje X \u2192 Segundos"
                    onTriggered: { panel.xAxisMode = panel.xAxisMode === 0 ? 1 : 0; panelGraphImage.refreshGraph() }
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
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
                MenuItem {
                    text: panel.snapCrosshair ? "Puntero libre" : "Seguir gráfica"
                    onTriggered: panel.snapCrosshair = !panel.snapCrosshair
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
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
                    text: "Añadir umbral"
                    onTriggered: panel.addThreshold()
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: "#ef4444"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: tr("clear_annotations")
                    enabled: markersModel.count > 0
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
                    Menu {
                        title: (panel.graphType === "trend" || panel.graphType === "trend_linear" ? "● " : "  ") + tr("type_trend")
                        background: Rectangle {
                            implicitWidth: 180
                            color: colors.surface || "#282840"
                            radius: 10
                            border.color: colors.border || "#334155"
                            border.width: 1
                        }
                        MenuItem {
                            text: (panel.graphType === "trend_linear" ? "● " : "  ") + tr("type_trend_linear")
                            onTriggered: { panel.graphType = "trend_linear"; panelGraphImage.refreshGraph() }
                            background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                            contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                        }
                        MenuItem {
                            text: (panel.graphType === "trend" ? "● " : "  ") + tr("type_trend_poly")
                            onTriggered: { panel.graphType = "trend"; panelGraphImage.refreshGraph() }
                            background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                            contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                        }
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

                // ── BMS-specific options ──
                MenuSeparator {
                    contentItem: Rectangle { implicitHeight: 1; color: colors.border || "#334155" }
                    visible: panel.isBms
                    height: visible ? implicitHeight : 0
                }
                MenuItem {
                    text: tr("bms_parse_log")
                    visible: panel.isBms
                    height: visible ? implicitHeight : 0
                    icon.source: panel.isBms ? iconSource("fa5s.database", colors.text || "#e2e8f0", 14) : ""
                    onTriggered: {
                        // Init DB + parse, same as dashboard button
                        var meta = graphManager.getGraphMeta(panel.graphId)
                        var logDir = meta.log_file.replace(/[^/\\]*$/, "")
                        var dbPath = logDir + "bms_data.db"
                        bmsManager.openDatabase(dbPath)
                        var result
                        if (panel.comSubtype === "com15")
                            result = bmsManager.parseCom15(meta.log_file)
                        else if (panel.comSubtype === "com14")
                            result = bmsManager.parseCom14(meta.log_file)
                        if (result) {
                            toastText.text = result.error === "already_processed"
                                ? "✓ Log ya procesado"
                                : result.error !== ""
                                    ? "✗ Error: " + result.error
                                    : "✓ " + result.rows + " registros insertados"
                            toastPopup.open()
                        }
                    }
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: tr("bms_view_dashboard")
                    visible: panel.isBms
                    height: visible ? implicitHeight : 0
                    icon.source: panel.isBms ? iconSource("fa5s.battery-three-quarters", colors.text || "#e2e8f0", 14) : ""
                    onTriggered: panel.bmsCurrentTab = 1
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                Menu {
                    id: bmsExportSubmenu
                    title: tr("bms_export_table")
                    visible: panel.isBms
                    height: visible ? implicitHeight : 0
                    enabled: bmsManager ? bmsManager.isOpen() : false

                    background: Rectangle {
                        implicitWidth: 180
                        color: colors.surface || "#282840"
                        radius: 10
                        border.color: colors.border || "#334155"
                        border.width: 1
                    }

                    Instantiator {
                        model: ["soh", "cell_params", "balance_c2c", "balance_p2c", "step_current", "recalibration", "q_sram"]
                        delegate: MenuItem {
                            required property string modelData
                            text: modelData
                            onTriggered: {
                                var meta = graphManager.getGraphMeta(panel.graphId)
                                var logDir = meta.log_file.replace(/[^/\\]*$/, "")
                                bmsSaveTableCsvDialog.pendingTable = modelData
                                bmsSaveTableCsvDialog.statusCallback = null
                                bmsSaveTableCsvDialog.currentFolder = "file:///" + logDir
                                bmsSaveTableCsvDialog.selectedFile = "file:///" + logDir + bmsManager.fileStemFor(modelData) + ".csv"
                                bmsSaveTableCsvDialog.open()
                            }
                            background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                            contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                        }
                        onObjectAdded: function(index, object) { bmsExportSubmenu.insertItem(index, object) }
                        onObjectRemoved: function(index, object) { bmsExportSubmenu.removeItem(object) }
                    }
                }
                MenuItem {
                    text: tr("bms_export_all_csv") || "Exportar CSV_tables (todo)"
                    visible: panel.isBms && (bmsManager ? bmsManager.isOpen() : false)
                    height: visible ? implicitHeight : 0
                    icon.source: visible ? iconSource("fa5s.file-export", colors.text || "#e2e8f0", 14) : ""
                    onTriggered: {
                        var meta = graphManager.getGraphMeta(panel.graphId)
                        var logDir = meta.log_file.replace(/[^/\\]*$/, "")
                        bmsExportTablesFolderDialog.pendingTables = []
                        bmsExportTablesFolderDialog.familyLabel = ""
                        bmsExportTablesFolderDialog.statusCallback = null
                        bmsExportTablesFolderDialog.currentFolder = "file:///" + logDir
                        bmsExportTablesFolderDialog.open()
                    }
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
                }
                MenuItem {
                    text: tr("bms_backup_db")
                    visible: panel.isBms && (bmsManager ? bmsManager.isOpen() : false)
                    height: visible ? implicitHeight : 0
                    onTriggered: {
                        var meta = graphManager.getGraphMeta(panel.graphId)
                        var logDir = meta.log_file.replace(/[^/\\]*$/, "")
                        var ts = new Date().toISOString().replace(/[:.]/g, "-").slice(0, 19)
                        var backupPath = logDir + "bms_data_backup_" + ts + ".db"
                        bmsManager.backupDatabase(backupPath)
                        toastText.text = "✓ Backup → " + backupPath.split(/[/\\]/).pop()
                        toastPopup.open()
                    }
                    background: Rectangle { color: parent.highlighted ? (colors.hover || "#334155") : "transparent"; radius: 6 }
                    contentItem: Text { text: parent.text; color: colors.text || "#e2e8f0"; font.pixelSize: 13; leftPadding: 8 }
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
                    Layout.preferredHeight: panel.bmsStandalone ? 0 : 42
                    visible: !panel.bmsStandalone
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

                // ── BMS Tab Bar (visible only for COM14/COM15 logs) ──
                Row {
                    Layout.fillWidth: true
                    spacing: 2
                    visible: panel.isBms && !panel.is1553

                    Repeater {
                        model: [
                            { label: tr("bms_tab_graph"), icon: "fa5s.chart-line", com15Only: false },
                            { label: tr("bms_tab_dashboard"), icon: "fa5s.battery-three-quarters", com15Only: false },
                            { label: "📊 Análisis COM15", icon: "fa5s.microscope", com15Only: true }
                        ]

                        Rectangle {
                            required property var modelData
                            required property int index
                            visible: (!modelData.com15Only || panel.comSubtype === "com15")
                                     && !(panel.bmsStandalone && index === 0)
                            width: visible ? Math.max(bmsTabLbl.implicitWidth + 48, 120) : 0
                            height: 34; radius: 8
                            color: panel.bmsCurrentTab === index ? (colors.accent || "#06b6d4") + "30"
                                 : bmsTabMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                            border.color: panel.bmsCurrentTab === index ? (colors.accent || "#06b6d4") : "transparent"
                            border.width: 1

                            Row {
                                anchors.centerIn: parent; spacing: 6
                                Image {
                                    source: iconSource(modelData.icon,
                                        panel.bmsCurrentTab === index ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8"), 13)
                                    sourceSize: Qt.size(13, 13); smooth: true
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    id: bmsTabLbl; text: modelData.label
                                    color: panel.bmsCurrentTab === index ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
                                    font.pixelSize: 13; font.bold: panel.bmsCurrentTab === index
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            MouseArea {
                                id: bmsTabMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: panel.bmsCurrentTab = index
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
                    visible: !panel.is1553 && (!panel.isBms || panel.bmsCurrentTab === 0)

                    Image {
                        id: panelGraphImage
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        anchors.topMargin: 2
                        anchors.bottomMargin: 4
                        fillMode: Image.Stretch
                        cache: false
                        visible: panel.panelTimelineMode === ""
                        property int cacheBust: 0

                        // Re-render when a graph is renamed so the title updates
                        Connections {
                            target: root
                            function onRenameVersionChanged() { panelGraphImage.refreshGraph() }
                        }

                        // Plot area margins (updated dynamically after each render)
                        property real plotLeft: 0.10
                        property real plotRight: 0.95
                        property real plotTop: 0.08
                        property real plotBottom: 0.88

                        onStatusChanged: {
                            if (status === Image.Ready && graphWidgetProvider) {
                                var ids = panel.combineIds || panel.graphId
                                if (ids === "") return
                                var m = graphWidgetProvider.getPlotMargins(ids)
                                if (m !== "") {
                                    var mg = JSON.parse(m)
                                    plotLeft   = mg.left
                                    plotRight  = mg.right
                                    plotTop    = mg.top
                                    plotBottom = mg.bottom
                                }
                            }
                        }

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
                            var xm = panel.xAxisMode

                            return "image://graphs/" + ids + "/" + bg + "/" + grid + "/" + line + "/" + txt + "/" + t + "/" + tp + "/" + zoom + "/" + xl + "/" + yl + "/" + xm + "/" + cacheBust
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
                        visible: panel.panelTimelineMode === ""
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        propagateComposedEvents: true

                        property bool tooltipVisible: false
                        property real tooltipX: 0
                        property real tooltipY: 0
                        property string tooltipText: ""
                        // Data values for axis labels
                        property string dataXText: ""
                        property string dataYText: ""
                        // Image offset due to PreserveAspectFit
                        property real imgOffX: (panelGraphImage.width  - panelGraphImage.paintedWidth)  / 2
                        property real imgOffY: (panelGraphImage.height - panelGraphImage.paintedHeight) / 2
                        // Plot-area pixel bounds (for crosshair lines)
                        property real plotPxLeft:   imgOffX + panelGraphImage.plotLeft   * panelGraphImage.paintedWidth
                        property real plotPxRight:  imgOffX + panelGraphImage.plotRight  * panelGraphImage.paintedWidth
                        property real plotPxTop:    imgOffY + panelGraphImage.plotTop    * panelGraphImage.paintedHeight
                        property real plotPxBottom: imgOffY + panelGraphImage.plotBottom * panelGraphImage.paintedHeight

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

                            // Zoom centered on mouse position (account for PreserveAspectFit offset)
                            var pw = panelGraphImage.paintedWidth  || 1
                            var ph = panelGraphImage.paintedHeight || 1
                            var normX = (mouseX - imgOffX) / pw
                            var normY = (mouseY - imgOffY) / ph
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
                            root.broadcastZoomX(panel.graphId, panel.zoomXMin, panel.zoomXMax)
                        }

                        onPositionChanged: function(mouse) {
                            // ── Middle-button pan ──
                            if (panning && !isNaN(panel.zoomXMin)) {
                                var dx = mouse.x - panLastX
                                var dy = mouse.y - panLastY
                                panLastX = mouse.x
                                panLastY = mouse.y

                                var plotW = (panelGraphImage.plotRight - panelGraphImage.plotLeft) * (panelGraphImage.paintedWidth || 1)
                                var plotH = (panelGraphImage.plotBottom - panelGraphImage.plotTop) * (panelGraphImage.paintedHeight || 1)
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
                                root.broadcastZoomX(panel.graphId, panel.zoomXMin, panel.zoomXMax)
                                tooltipVisible = false
                                return
                            }

                            // ── Tooltip on hover ──
                            if (!graphWidgetProvider || panel.graphId === "" || isNaN(panel.zoomXMin)) {
                                tooltipVisible = false
                                return
                            }
                            // Only show tooltip inside approximate plot area
                            var pw = panelGraphImage.paintedWidth  || 1
                            var ph = panelGraphImage.paintedHeight || 1
                            var normX = (mouse.x - imgOffX) / pw
                            var normY = (mouse.y - imgOffY) / ph
                            if (normX < panelGraphImage.plotLeft || normX > panelGraphImage.plotRight ||
                                normY < panelGraphImage.plotTop || normY > panelGraphImage.plotBottom) {
                                tooltipVisible = false
                                return
                            }
                            var plotNormX = (normX - panelGraphImage.plotLeft) / (panelGraphImage.plotRight - panelGraphImage.plotLeft)
                            var plotNormY = (normY - panelGraphImage.plotTop) / (panelGraphImage.plotBottom - panelGraphImage.plotTop)

                            if (panel.snapCrosshair) {
                                // Snap to nearest data point
                                var result = graphWidgetProvider.getNearestPoint(
                                    panel.graphId, plotNormX, plotNormY,
                                    panel.zoomXMin, panel.zoomXMax,
                                    panel.zoomYMin, panel.zoomYMax
                                )
                                if (result === "") { tooltipVisible = false; return }
                                var pt = JSON.parse(result)
                                var screenFracX = panelGraphImage.plotLeft + pt.px * (panelGraphImage.plotRight - panelGraphImage.plotLeft)
                                var screenFracY = panelGraphImage.plotTop + pt.py * (panelGraphImage.plotBottom - panelGraphImage.plotTop)
                                tooltipX = imgOffX + screenFracX * pw
                                tooltipY = imgOffY + screenFracY * ph
                                var xLabel = (panel.showUnits && panel.xUnit) ? panel.xUnit : "X"
                                var yLabel = (panel.showUnits && panel.yUnit) ? panel.yUnit : "Y"
                                dataXText = xLabel + ": " + pt.x
                                dataYText = yLabel + ": " + pt.y
                            } else {
                                // Free pointer — show data coords at mouse position
                                tooltipX = mouse.x
                                tooltipY = mouse.y
                                var dataX = panel.zoomXMin + plotNormX * (panel.zoomXMax - panel.zoomXMin)
                                var dataY = panel.zoomYMax - plotNormY * (panel.zoomYMax - panel.zoomYMin)
                                var xLabel2 = (panel.showUnits && panel.xUnit) ? panel.xUnit : "X"
                                var yLabel2 = (panel.showUnits && panel.yUnit) ? panel.yUnit : "Y"
                                dataXText = xLabel2 + ": " + dataX.toFixed(4)
                                dataYText = yLabel2 + ": " + dataY.toFixed(4)
                            }
                            tooltipText = dataXText + "\n" + dataYText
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

                    // ── CROSSHAIR SYSTEM ──
                    // Vertical crosshair line
                    Rectangle {
                        visible: graphMouseArea.tooltipVisible
                        x: graphMouseArea.tooltipX
                        y: graphMouseArea.plotPxTop
                        width: 1
                        height: graphMouseArea.plotPxBottom - graphMouseArea.plotPxTop
                        color: colors.accent || "#06b6d4"
                        opacity: 0.55
                        z: 9
                    }
                    // Horizontal crosshair line
                    Rectangle {
                        visible: graphMouseArea.tooltipVisible
                        x: graphMouseArea.plotPxLeft
                        y: graphMouseArea.tooltipY
                        width: graphMouseArea.plotPxRight - graphMouseArea.plotPxLeft
                        height: 1
                        color: colors.accent || "#06b6d4"
                        opacity: 0.55
                        z: 9
                    }

                    // ── X-axis label (bottom of plot) ──
                    Rectangle {
                        visible: graphMouseArea.tooltipVisible
                        x: graphMouseArea.tooltipX - width / 2
                        y: graphMouseArea.plotPxBottom + 2
                        width: xAxisLabel.implicitWidth + 12
                        height: xAxisLabel.implicitHeight + 6
                        radius: 4
                        color: colors.accent || "#06b6d4"
                        z: 11

                        Text {
                            id: xAxisLabel
                            anchors.centerIn: parent
                            text: graphMouseArea.dataXText
                            color: "#ffffff"
                            font.pixelSize: 10
                            font.family: "Consolas"
                            font.bold: true
                        }
                    }

                    // ── Y-axis label (left of plot) ──
                    Rectangle {
                        visible: graphMouseArea.tooltipVisible
                        x: Math.max(2, graphMouseArea.plotPxLeft - width - 2)
                        y: graphMouseArea.tooltipY - height / 2
                        width: yAxisLabel.implicitWidth + 12
                        height: yAxisLabel.implicitHeight + 6
                        radius: 4
                        color: colors.accent || "#06b6d4"
                        z: 11

                        Text {
                            id: yAxisLabel
                            anchors.centerIn: parent
                            text: graphMouseArea.dataYText
                            color: "#ffffff"
                            font.pixelSize: 10
                            font.family: "Consolas"
                            font.bold: true
                        }
                    }

                    // ── Snap point outer glow ──
                    Rectangle {
                        visible: graphMouseArea.tooltipVisible
                        width: 18; height: 18; radius: 9
                        x: graphMouseArea.tooltipX - 9
                        y: graphMouseArea.tooltipY - 9
                        color: "transparent"
                        border.color: colors.accent || "#06b6d4"
                        border.width: 2
                        opacity: 0.4
                        z: 10
                    }
                    // ── Snap point inner dot ──
                    Rectangle {
                        visible: graphMouseArea.tooltipVisible
                        width: 10; height: 10; radius: 5
                        x: graphMouseArea.tooltipX - 5
                        y: graphMouseArea.tooltipY - 5
                        color: colors.accent || "#06b6d4"
                        border.color: "#ffffff"
                        border.width: 1.5
                        z: 10
                    }

                    // ── Tooltip popup (top-right of crosshair) ──
                    Rectangle {
                        id: tooltipBubble
                        visible: graphMouseArea.tooltipVisible
                        x: {
                            var tx = graphMouseArea.tooltipX + 16
                            if (tx + width > panelGraphImage.width - 8)
                                tx = graphMouseArea.tooltipX - width - 16
                            return tx
                        }
                        y: {
                            var ty = graphMouseArea.tooltipY - height - 12
                            if (ty < 4)
                                ty = graphMouseArea.tooltipY + 16
                            return ty
                        }
                        width: tooltipContent.implicitWidth + 20
                        height: tooltipContent.implicitHeight + 14
                        radius: 8
                        color: Qt.rgba(0.05, 0.07, 0.12, 0.92)
                        border.color: colors.accent || "#06b6d4"
                        border.width: 1
                        z: 12

                        Column {
                            id: tooltipContent
                            anchors.centerIn: parent
                            spacing: 2

                            Row {
                                spacing: 6
                                Rectangle {
                                    width: 3; height: ttxText.implicitHeight
                                    radius: 1.5
                                    color: colors.accent || "#06b6d4"
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    id: ttxText
                                    text: graphMouseArea.dataXText
                                    color: "#e2e8f0"
                                    font.pixelSize: 12
                                    font.family: "Consolas"
                                }
                            }
                            Row {
                                spacing: 6
                                Rectangle {
                                    width: 3; height: ttyText.implicitHeight
                                    radius: 1.5
                                    color: colors.primary || "#7c3aed"
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    id: ttyText
                                    text: graphMouseArea.dataYText
                                    color: "#e2e8f0"
                                    font.pixelSize: 12
                                    font.family: "Consolas"
                                    font.bold: true
                                }
                            }
                        }
                    }

                    // ═══════════════════════════════════════
                    //  THRESHOLD LINES (horizontal)
                    // ═══════════════════════════════════════
                    Repeater {
                        model: thresholdsModel
                        delegate: Item {
                            anchors.fill: panelGraphImage
                            z: 4
                            visible: !isNaN(panel.zoomYMin)

                            property real py: panel.dataToPixelY(model.y)
                            property bool inView: py >= graphMouseArea.plotPxTop && py <= graphMouseArea.plotPxBottom

                            // Dashed threshold line
                            Rectangle {
                                visible: parent.inView
                                x: graphMouseArea.plotPxLeft
                                y: parent.py
                                width: graphMouseArea.plotPxRight - graphMouseArea.plotPxLeft
                                height: model.style === "critical" ? 2 : 1
                                color: model.color || "#ef4444"
                                opacity: 0.7
                            }

                            // Label badge
                            Rectangle {
                                visible: parent.inView
                                x: graphMouseArea.plotPxRight - width - 4
                                y: parent.py - height - 2
                                width: threshLabel.implicitWidth + 10
                                height: threshLabel.implicitHeight + 4
                                radius: 3
                                color: (model.color || "#ef4444") + "30"
                                border.color: model.color || "#ef4444"
                                border.width: 0.5

                                Text {
                                    id: threshLabel
                                    anchors.centerIn: parent
                                    text: (model.label || "") + " " + model.y.toFixed(2)
                                    color: model.color || "#ef4444"
                                    font.pixelSize: 9
                                    font.family: "Consolas"
                                    font.bold: true
                                }
                            }

                            // Draggable handle
                            Rectangle {
                                visible: parent.inView
                                x: graphMouseArea.plotPxLeft - 8
                                y: parent.py - 5
                                width: 10; height: 10; radius: 5
                                color: model.color || "#ef4444"
                                border.color: "#ffffff"; border.width: 1
                                z: 5

                                MouseArea {
                                    anchors.fill: parent
                                    drag.target: parent
                                    drag.axis: Drag.YAxis
                                    drag.minimumY: graphMouseArea.plotPxTop - 5
                                    drag.maximumY: graphMouseArea.plotPxBottom - 5
                                    cursorShape: Qt.SizeVerCursor
                                    onPositionChanged: {
                                        if (drag.active) {
                                            var newY = panel.pixelToDataY(parent.y + 5)
                                            thresholdsModel.setProperty(model.index, "y", newY)
                                        }
                                    }
                                    onReleased: panel.saveThresholds()
                                }
                            }

                            // Delete button on hover
                            Rectangle {
                                visible: parent.inView && threshDeleteMA.containsMouse
                                x: graphMouseArea.plotPxLeft - 22
                                y: parent.py - 7
                                width: 14; height: 14; radius: 7
                                color: "#ef4444"
                                Text { anchors.centerIn: parent; text: "×"; color: "#fff"; font.pixelSize: 10; font.bold: true }
                                MouseArea {
                                    id: threshDeleteMA
                                    anchors.fill: parent; hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        thresholdsModel.remove(model.index)
                                        panel.saveThresholds()
                                    }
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
                                    var xl = (panel.showUnits && panel.xUnit) ? panel.xUnit : "X"
                                    var yl = (panel.showUnits && panel.yUnit) ? panel.yUnit : "Y"
                                    markerLabel = xl + ": " + pt.x + "  " + yl + ": " + pt.y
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
                        function onThemeChanged() {
                            if (panel.panelTimelineMode !== "") genericTimeline.doPlot()
                            else panelGraphImage.reload()
                        }
                    }

                    // ── Generic Timeline Canvas (COM/CSV) ──
                    Item {
                        id: genericTimeline
                        anchors.fill: parent
                        visible: panel.panelTimelineMode !== "" && !panel.is1553
                        z: 10

                        property var tlX: []
                        property var tlSeries: []
                        property var tlSegments: []
                        property real tlT0: 0
                        property real vxMin: 0
                        property real vxMax: 1
                        property real vyMin: 0
                        property real vyMax: 1
                        property real dxMin: 0
                        property real dxMax: 1
                        property real dyMin: 0
                        property real dyMax: 1
                        property bool tlReady: false

                        function doPlot() {
                            if (panel.panelTimelineIds.length < 2) { tlReady = false; return }
                            var meta = graphManager.getGraphMeta(panel.graphId)
                            var cols_list = meta.columns || []
                            if (cols_list.length === 0) {
                                var col = meta.column
                                if (col !== undefined && col >= 0) cols_list = [col]
                                else cols_list = [0]
                            }
                            var raw = graphManager.get1553TimelineData(
                                JSON.stringify(panel.panelTimelineIds),
                                JSON.stringify(cols_list), 4000,
                                panel.panelTimelineMode)
                            if (raw === "{}") { tlReady = false; return }
                            var d = JSON.parse(raw)
                            tlX = d.x; tlSeries = d.series
                            tlT0 = d.t0 || 0; tlSegments = d.segments || []
                            dxMin = d.xmin; dxMax = d.xmax
                            dyMin = d.ymin; dyMax = d.ymax
                            vxMin = d.xmin; vxMax = d.xmax
                            vyMin = d.ymin; vyMax = d.ymax
                            tlReady = true
                            gtlCanvas.requestPaint()
                        }

                        function resetView() {
                            vxMin = dxMin; vxMax = dxMax; vyMin = dyMin; vyMax = dyMax
                            gtlCanvas.requestPaint()
                        }

                        function clearTimeline() {
                            panel.panelTimelineIds = []
                            panel.panelTimelineMode = ""
                            tlReady = false; tlSegments = []
                        }

                        Canvas {
                            id: gtlCanvas
                            anchors.fill: parent
                            anchors.margins: 4
                            visible: genericTimeline.tlReady
                            renderStrategy: Canvas.Threaded

                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()

                            property real mLeft: 70
                            property real mTop: 20
                            property real mRight: 20
                            property real mBottom: 30
                            property real plotW: Math.max(1, width - mLeft - mRight)
                            property real plotH: Math.max(1, height - mTop - mBottom)

                            onPaint: {
                                var ctx = getContext("2d")
                                var w = width, h = height
                                ctx.clearRect(0, 0, w, h)
                                if (!genericTimeline.tlReady) return

                                var xArr = genericTimeline.tlX
                                var series = genericTimeline.tlSeries
                                var n = xArr.length
                                if (n < 2) return

                                var ml = mLeft, mt = mTop, pw = plotW, ph = plotH
                                var vxMin = genericTimeline.vxMin, vxMax = genericTimeline.vxMax
                                var vyMin = genericTimeline.vyMin, vyMax = genericTimeline.vyMax
                                var xRange = vxMax - vxMin || 1
                                var yRange = vyMax - vyMin || 1

                                // Background
                                ctx.fillStyle = colors.graphBg || "#0f172a"
                                ctx.fillRect(ml, mt, pw, ph)

                                // Grid + Y labels
                                var gridColor = colors.graphGrid || "#1e293b"
                                ctx.lineWidth = 1
                                function _niceStep(range, tgt) {
                                    var rough = range / tgt
                                    var mag = Math.pow(10, Math.floor(Math.log10(rough)))
                                    var frac = rough / mag
                                    if (frac <= 1.5) return mag
                                    if (frac <= 3.5) return 2 * mag
                                    if (frac <= 7.5) return 5 * mag
                                    return 10 * mag
                                }
                                function _fmtAxis(v) {
                                    var a = Math.abs(v)
                                    if (a === 0) return "0"
                                    if (a >= 10000) return v.toFixed(0)
                                    if (a >= 100) return v.toFixed(1)
                                    if (a >= 1) return v.toFixed(2)
                                    return v.toPrecision(3)
                                }
                                var yStep = _niceStep(yRange, 5)
                                var yStart = Math.ceil(vyMin / yStep) * yStep
                                ctx.font = "10px Consolas"
                                ctx.fillStyle = (colors.textSecondary || "#94a3b8") + "b0"
                                ctx.textAlign = "right"; ctx.textBaseline = "middle"
                                for (var yy = yStart; yy <= vyMax; yy += yStep) {
                                    var py = mt + ph - ((yy - vyMin) / yRange) * ph
                                    ctx.strokeStyle = gridColor; ctx.beginPath()
                                    ctx.moveTo(ml, py); ctx.lineTo(ml + pw, py); ctx.stroke()
                                    ctx.fillText(_fmtAxis(yy), ml - 6, py)
                                }
                                var xStep = _niceStep(xRange, 6)
                                var xStart = Math.ceil(vxMin / xStep) * xStep
                                ctx.textAlign = "center"; ctx.textBaseline = "top"
                                for (var xx = xStart; xx <= vxMax; xx += xStep) {
                                    var px = ml + ((xx - vxMin) / xRange) * pw
                                    ctx.strokeStyle = gridColor; ctx.beginPath()
                                    ctx.moveTo(px, mt); ctx.lineTo(px, mt + ph); ctx.stroke()
                                    ctx.fillText(_fmtAxis(xx) + "s", px, mt + ph + 4)
                                }

                                // Border
                                ctx.strokeStyle = (colors.border || "#334155") + "80"
                                ctx.lineWidth = 1; ctx.strokeRect(ml, mt, pw, ph)

                                // Clip
                                ctx.save()
                                ctx.beginPath(); ctx.rect(ml, mt, pw, ph); ctx.clip()

                                // Segment separators
                                if (genericTimeline.tlSegments.length > 1) {
                                    var _segs = genericTimeline.tlSegments
                                    var _segColors = ["#3b82f6", "#10b981", "#f59e0b", "#ec4899", "#8b5cf6", "#06b6d4"]
                                    for (var _si = 0; _si < _segs.length; _si++) {
                                        var _seg = _segs[_si]
                                        var _sx1 = ml + ((_seg.startX - vxMin) / xRange) * pw
                                        var _sx2 = ml + ((_seg.endX - vxMin) / xRange) * pw
                                        var _sCol = _segColors[_si % _segColors.length]
                                        ctx.fillStyle = _sCol + "0a"
                                        ctx.fillRect(_sx1, mt, _sx2 - _sx1, ph)
                                        if (_si > 0) {
                                            ctx.strokeStyle = _sCol + "60"
                                            ctx.lineWidth = 1; ctx.setLineDash([5, 4])
                                            ctx.beginPath(); ctx.moveTo(_sx1, mt); ctx.lineTo(_sx1, mt + ph); ctx.stroke()
                                            ctx.setLineDash([])
                                        }
                                        var _midSx = (_sx1 + _sx2) / 2
                                        if (_midSx > ml && _midSx < ml + pw) {
                                            ctx.font = "bold 9px Consolas"
                                            ctx.fillStyle = _sCol
                                            ctx.textAlign = "center"; ctx.textBaseline = "bottom"
                                            ctx.fillText(_seg.name, _midSx, mt + ph - 4)
                                        }
                                    }
                                }

                                // Data series
                                for (var si = 0; si < series.length; si++) {
                                    var s = series[si]
                                    var yArr = s.y
                                    var isStep = (s.chartType === "step")
                                    ctx.strokeStyle = s.color
                                    ctx.lineWidth = series.length > 8 ? 1.0 : 1.5
                                    ctx.beginPath()
                                    var started = false
                                    var prevSy = 0
                                    for (var j = 0; j < n && j < yArr.length; j++) {
                                        var xv = xArr[j], yv = yArr[j]
                                        if (xv !== xv || yv !== yv) { if (started) { ctx.stroke(); ctx.beginPath(); started = false }; continue }
                                        if (xv < vxMin || xv > vxMax) continue
                                        var sx = ml + ((xv - vxMin) / xRange) * pw
                                        var sy = mt + ph - ((yv - vyMin) / yRange) * ph
                                        if (!started) { ctx.moveTo(sx, sy); started = true }
                                        else if (isStep) { ctx.lineTo(sx, prevSy); ctx.lineTo(sx, sy) }
                                        else { ctx.lineTo(sx, sy) }
                                        prevSy = sy
                                    }
                                    ctx.stroke()
                                }
                                ctx.restore()
                            }
                        }

                        // Timeline badge (bottom-left)
                        Rectangle {
                            visible: genericTimeline.tlReady
                            anchors.left: parent.left; anchors.bottom: parent.bottom
                            anchors.leftMargin: 78; anchors.bottomMargin: 38
                            width: _gtlBadgeCol.implicitWidth + 20
                            height: _gtlBadgeCol.implicitHeight + 12
                            radius: 6; color: Qt.rgba(0.02, 0.04, 0.10, 0.85)
                            border.color: "#3b82f680"

                            Column {
                                id: _gtlBadgeCol; x: 8; y: 6; spacing: 3
                                Row {
                                    spacing: 6
                                    Image {
                                        source: iconSource("fa5s.layer-group", "#3b82f6", 10)
                                        sourceSize: Qt.size(10, 10); smooth: true
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: "Timeline (" + (panel.panelTimelineMode === "gaps" ? tr("timeline_gaps") : tr("timeline_consecutive")) + ")"
                                        color: "#3b82f6"; font.pixelSize: 10; font.bold: true
                                    }
                                    Rectangle {
                                        width: 14; height: 14; radius: 7
                                        color: _gtlCloseMa.containsMouse ? "#ef4444" : "#ef444440"
                                        Text { anchors.centerIn: parent; text: "\u00d7"; color: "#fff"; font.pixelSize: 10; font.bold: true }
                                        MouseArea { id: _gtlCloseMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: genericTimeline.clearTimeline() }
                                    }
                                }
                                Repeater {
                                    model: genericTimeline.tlSegments.length
                                    Row {
                                        required property int index
                                        spacing: 4
                                        property var seg: genericTimeline.tlSegments[index] || {}
                                        property var _segColors: ["#3b82f6", "#10b981", "#f59e0b", "#ec4899", "#8b5cf6", "#06b6d4"]
                                        Rectangle { width: 8; height: 8; radius: 2; color: _segColors[index % _segColors.length]; anchors.verticalCenter: parent.verticalCenter }
                                        Text { text: seg.name || ""; color: colors.text || "#e2e8f0"; font.pixelSize: 9 }
                                    }
                                }
                            }
                        }

                        // Pan / zoom mouse area
                        MouseArea {
                            anchors.fill: parent
                            visible: genericTimeline.tlReady
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            property bool panning: false
                            property real plX: 0; property real plY: 0

                            onPressed: function(mouse) {
                                if (mouse.button === Qt.LeftButton) {
                                    panning = true; plX = mouse.x; plY = mouse.y
                                }
                            }
                            onReleased: { panning = false }
                            onPositionChanged: function(mouse) {
                                if (!panning) return
                                var ml = gtlCanvas.mLeft, pw = gtlCanvas.plotW, ph = gtlCanvas.plotH
                                var xRange = genericTimeline.vxMax - genericTimeline.vxMin
                                var yRange = genericTimeline.vyMax - genericTimeline.vyMin
                                var dx = -(mouse.x - plX) / pw * xRange
                                var dy = (mouse.y - plY) / ph * yRange
                                genericTimeline.vxMin += dx; genericTimeline.vxMax += dx
                                genericTimeline.vyMin += dy; genericTimeline.vyMax += dy
                                plX = mouse.x; plY = mouse.y
                                gtlCanvas.requestPaint()
                            }
                            onWheel: function(wheel) {
                                var factor = wheel.angleDelta.y > 0 ? 0.85 : 1.18
                                var ml = gtlCanvas.mLeft, pw = gtlCanvas.plotW, ph = gtlCanvas.plotH
                                var normX = (wheel.x - ml) / pw
                                var normY = 1.0 - (wheel.y - gtlCanvas.mTop) / ph
                                var xRange = genericTimeline.vxMax - genericTimeline.vxMin
                                var yRange = genericTimeline.vyMax - genericTimeline.vyMin
                                var cx = genericTimeline.vxMin + normX * xRange
                                var cy = genericTimeline.vyMin + normY * yRange
                                var newXr = xRange * factor, newYr = yRange * factor
                                genericTimeline.vxMin = cx - normX * newXr
                                genericTimeline.vxMax = cx + (1 - normX) * newXr
                                genericTimeline.vyMin = cy - normY * newYr
                                genericTimeline.vyMax = cy + (1 - normY) * newYr
                                gtlCanvas.requestPaint()
                            }
                            onDoubleClicked: genericTimeline.resetView()
                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    _gtlCtxMenu.popup()
                                }
                            }
                        }

                        Menu {
                            id: _gtlCtxMenu; width: 200
                            MenuItem {
                                text: "Ver todo"
                                onTriggered: genericTimeline.resetView()
                            }
                            MenuSeparator {}
                            MenuItem {
                                text: "Cerrar timeline"
                                icon.source: iconSource("fa5s.times-circle", "#ef4444", 14)
                                onTriggered: genericTimeline.clearTimeline()
                            }
                        }
                    }
                }

                // ═══════════════════════════════════════
                //  BMS DASHBOARD VIEW
                // ═══════════════════════════════════════
                Rectangle {
                    id: bmsContainer
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 8
                    color: colors.graphBg || "#0f172a"
                    clip: true
                    visible: panel.isBms && panel.bmsCurrentTab === 1

                    property bool dbReady: false
                    property var sohData: null
                    property var balancingData: null
                    property var impedanceData: null
                    property var recalData: null
                    property var timelineData: null
                    property int totalC2c: 0
                    property int totalP2c: 0
                    property string selectedCellGroup: "1-8"
                    property string selectedLogsFolder: ""
                    property string selectedLogsSummary: ""
                    property int selectedLogsCount: 0
                    property var pendingForeignDbs: []
                    // ── Selección de franjas (compartida con tab COM15) ──
                    property var selectedPeriods: []
                    property string franjaSource: "reports"  // "reports" | "auto"
                    // Filtros por tipo de log (afectan a la tabla del dashboard)
                    property bool showCom14: true
                    property bool showCom15: true

                    onSelectedPeriodsChanged: {
                        // Refresh tab COM15 charts when the active franjas change
                        if (typeof bmsAnalysisContainer !== "undefined"
                                && bmsAnalysisContainer
                                && bmsAnalysisContainer.visible
                                && bmsContainer.dbReady) {
                            bmsAnalysisContainer.loadSubTab()
                        }
                    }

                    onVisibleChanged: {
                        if (visible) {
                            initBmsDb()
                            refreshDashboard()
                        }
                    }

                    onSelectedCellGroupChanged: {
                        if (dbReady) {
                            impedanceData = bmsManager.queryCellImpedance(selectedCellGroup)
                        }
                    }

                    function initBmsDb() {
                        if (bmsContainer.dbReady) return
                        if (panel.bmsStandalone) {
                            bmsContainer.openFolderDatabase(panel.bmsStandaloneFolder)
                            return
                        }
                        var meta = graphManager.getGraphMeta(panel.graphId)
                        var logDir = meta.log_file.replace(/[^/\\]*$/, "")
                        var dbPath = logDir + "bms_data.db"
                        bmsManager.openDatabase(dbPath)
                        bmsContainer.dbReady = true
                    }

                    function parseCurrent() {
                        if (panel.bmsStandalone) {
                            bmsFolderDialog.open()
                            return null
                        }
                        initBmsDb()
                        var meta = graphManager.getGraphMeta(panel.graphId)
                        var result
                        if (panel.comSubtype === "com15") {
                            result = bmsManager.parseCom15(meta.log_file)
                        } else if (panel.comSubtype === "com14") {
                            result = bmsManager.parseCom14(meta.log_file)
                        }
                        if (result && (result.error === "" || result.error === "already_processed")) {
                            refreshDashboard()
                        }
                        return result
                    }

                    function openFolderDatabase(folderPath) {
                        if (!folderPath || !bmsManager)
                            return
                        var normalized = folderPath.replace(/\\/g, "/")
                        var dbPath = normalized + "/bms_data.db"
                        if (!bmsManager.isOpen() || bmsManager.dbPath() !== dbPath) {
                            bmsManager.openDatabase(dbPath)
                        }
                        bmsContainer.dbReady = true
                    }

                    function loadCandidateLogs(folderPath) {
                        if (!folderPath || !bmsManager)
                            return
                        openFolderDatabase(folderPath)
                        selectedLogsFolder = folderPath.replace(/\\/g, "/")
                        bmsImportLogsModel.clear()
                        var files = bmsManager.findCandidateLogs(selectedLogsFolder)
                        for (var i = 0; i < files.length; i++) {
                            bmsImportLogsModel.append({
                                name: files[i].name,
                                path: files[i].path,
                                comType: files[i].com_type,
                                processed: files[i].processed,
                                selected: !files[i].processed
                            })
                        }
                        selectedLogsCount = files.length
                        selectedLogsSummary = files.length === 0
                            ? "No se encontraron logs COM14/COM15 en la carpeta"
                            : files.length + " logs candidatos encontrados"

                        // ── Detect external (foreign) SQLite DBs in the folder ──
                        var dbs = bmsManager.findDatabases(selectedLogsFolder)
                        var foreign = []
                        var nativePath = (selectedLogsFolder + "/bms_data.db").replace(/\\/g, "/")
                        for (var k = 0; k < dbs.length; k++) {
                            var d = dbs[k]
                            if (d.kind === "foreign" && d.row_count > 0 && d.path !== nativePath) {
                                foreign.push(d)
                            }
                        }
                        bmsContainer.pendingForeignDbs = foreign
                        if (foreign.length > 0) {
                            bmsExternalDbDialog.open()
                        } else {
                            bmsImportDialog.open()
                        }
                    }

                    function importForeignDbAt(idx) {
                        var list = bmsContainer.pendingForeignDbs || []
                        if (idx < 0 || idx >= list.length) return
                        var d = list[idx]
                        openFolderDatabase(selectedLogsFolder)
                        var res = bmsManager.importForeignDatabase(d.path)
                        if (res && res.error === "") {
                            bmsStatusText.text = "✓ Importados " + (res.total || 0) + " registros desde " + d.name
                            refreshDashboard()
                        } else {
                            bmsStatusText.text = "✗ Error importando " + d.name + ": " + (res ? res.error : "desconocido")
                        }
                    }

                    function parseSelectedLogs() {
                        if (!selectedLogsFolder || !bmsManager)
                            return
                        openFolderDatabase(selectedLogsFolder)
                        var inserted = 0
                        var alreadyProcessed = 0
                        var selectedCount = 0
                        var errors = []
                        var needsRefresh = false
                        for (var i = 0; i < bmsImportLogsModel.count; i++) {
                            var item = bmsImportLogsModel.get(i)
                            if (!item.selected)
                                continue
                            selectedCount += 1
                            var result = item.comType === "com15"
                                ? bmsManager.parseCom15(item.path)
                                : bmsManager.parseCom14(item.path)
                            if (!result || result.error === "") {
                                inserted += result ? (result.rows || 0) : 0
                                needsRefresh = true
                                bmsImportLogsModel.setProperty(i, "processed", true)
                            } else if (result.error === "already_processed") {
                                alreadyProcessed += 1
                                needsRefresh = true
                                bmsImportLogsModel.setProperty(i, "processed", true)
                            } else {
                                errors.push(item.name + ": " + result.error)
                            }
                        }
                        if (needsRefresh)
                            refreshDashboard()
                        if (selectedCount === 0) {
                            bmsStatusText.text = "Selecciona al menos un log COM14/COM15"
                        } else if (errors.length > 0) {
                            bmsStatusText.text = "✗ " + errors.join(" | ")
                        } else {
                            bmsStatusText.text = "✓ " + inserted + " registros insertados; " + alreadyProcessed + " logs ya procesados"
                        }
                    }

                    function refreshDashboard() {
                        sohData = bmsManager.querySohTimeSeries("")
                        balancingData = bmsManager.queryBalancingHistogram()
                        impedanceData = bmsManager.queryCellImpedance(selectedCellGroup)
                        recalData = bmsManager.queryRecalibrationAll()
                        timelineData = bmsManager.queryCom14States()
                        // Count totals from histogram
                        if (balancingData && !balancingData.error) {
                            var sumC2c = 0, sumP2c = 0
                            for (var i = 0; i < 24; i++) {
                                sumC2c += (balancingData.c2c_inj[i] || 0)
                                sumP2c += (balancingData.p2c_inj[i] || 0)
                            }
                            totalC2c = sumC2c
                            totalP2c = sumP2c
                        }
                    }

                    ListModel { id: bmsImportLogsModel }

                    FolderDialog {
                        id: bmsFolderDialog
                        title: "Seleccionar carpeta con logs BMS"
                        currentFolder: graphManager ? ("file:///" + graphManager.logsDirectory()) : ""
                        onAccepted: {
                            var path = selectedFolder.toString()
                            if (Qt.platform.os === "windows") path = path.replace("file:///", "")
                            else path = path.replace("file://", "")
                            path = decodeURIComponent(path)
                            bmsContainer.loadCandidateLogs(path)
                        }
                    }

                    // ── External (foreign-schema) DB import dialog ──
                    Dialog {
                        id: bmsExternalDbDialog
                        title: "Base de datos existente detectada"
                        anchors.centerIn: parent
                        modal: true
                        width: Math.min(640, root.width * 0.75)
                        padding: 18
                        standardButtons: Dialog.NoButton

                        background: Rectangle {
                            color: colors.surface || "#282840"
                            radius: 12
                            border.color: colors.border || "#334155"
                            border.width: 1
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 12

                            Text {
                                Layout.fillWidth: true
                                text: "Se ha detectado una base de datos SQLite ya procesada en la carpeta.\n"
                                    + "Puedes importar sus datos a la BD local para verlos junto al resto, o ignorarla y solo importar logs crudos."
                                color: colors.text || "#e2e8f0"
                                font.pixelSize: 13
                                wrapMode: Text.WordWrap
                            }

                            Repeater {
                                model: bmsContainer.pendingForeignDbs.length
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: dbRow.implicitHeight + 16
                                    radius: 8
                                    color: colors.graphBg || "#0f172a"
                                    border.color: colors.border || "#334155"
                                    border.width: 1
                                    property var db: bmsContainer.pendingForeignDbs[index]

                                    RowLayout {
                                        id: dbRow
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 12

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 3
                                            Text {
                                                text: parent.parent.db ? parent.parent.db.name : ""
                                                color: colors.text || "#e2e8f0"
                                                font.pixelSize: 13
                                                font.bold: true
                                                elide: Text.ElideMiddle
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: parent.parent.db
                                                    ? (parent.parent.db.row_count + " registros · " +
                                                       parent.parent.db.min_date + " → " + parent.parent.db.max_date)
                                                    : ""
                                                color: "#94a3b8"
                                                font.pixelSize: 11
                                            }
                                        }

                                        Button {
                                            text: "Importar"
                                            onClicked: {
                                                bmsContainer.importForeignDbAt(index)
                                                bmsExternalDbDialog.close()
                                                bmsImportDialog.open()
                                            }
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 8
                                Item { Layout.fillWidth: true }
                                Button {
                                    text: "Saltar e importar logs"
                                    onClicked: {
                                        bmsExternalDbDialog.close()
                                        bmsImportDialog.open()
                                    }
                                }
                            }
                        }
                    }

                    Dialog {
                        id: bmsImportDialog
                        title: "Importar logs BMS"
                        anchors.centerIn: parent
                        width: Math.min(760, root.width * 0.85)
                        height: Math.min(560, root.height * 0.85)
                        modal: true
                        padding: 16

                        background: Rectangle {
                            color: colors.surface || "#282840"
                            radius: 12
                            border.color: colors.border || "#334155"
                            border.width: 1
                        }

                        header: Rectangle {
                            height: 46
                            color: "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: "Logs candidatos COM14/COM15"
                                color: colors.text || "#e2e8f0"
                                font.pixelSize: 16
                                font.bold: true
                            }
                        }

                        footer: Rectangle {
                            height: 56
                            color: "transparent"
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 10
                                Button {
                                    text: "Marcar no procesados"
                                    onClicked: {
                                        for (var i = 0; i < bmsImportLogsModel.count; i++) {
                                            var item = bmsImportLogsModel.get(i)
                                            bmsImportLogsModel.setProperty(i, "selected", !item.processed)
                                        }
                                    }
                                }
                                Button {
                                    text: "Desmarcar todo"
                                    onClicked: {
                                        for (var i = 0; i < bmsImportLogsModel.count; i++)
                                            bmsImportLogsModel.setProperty(i, "selected", false)
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                Button {
                                    text: "Cerrar"
                                    onClicked: bmsImportDialog.close()
                                }
                                Button {
                                    text: "Parsear seleccionados"
                                    onClicked: {
                                        bmsContainer.parseSelectedLogs()
                                        bmsImportDialog.close()
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 10

                            Text {
                                Layout.fillWidth: true
                                text: bmsContainer.selectedLogsFolder === ""
                                    ? ""
                                    : "Carpeta: " + bmsContainer.selectedLogsFolder
                                color: colors.textSecondary || "#94a3b8"
                                font.pixelSize: 12
                                wrapMode: Text.WrapAnywhere
                            }

                            Text {
                                Layout.fillWidth: true
                                text: bmsContainer.selectedLogsSummary
                                color: colors.text || "#e2e8f0"
                                font.pixelSize: 13
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 8
                                color: colors.background || "#1e1e2e"
                                border.color: colors.border || "#334155"

                                ListView {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    clip: true
                                    spacing: 6
                                    model: bmsImportLogsModel

                                    delegate: Rectangle {
                                        required property int index
                                        required property string name
                                        required property string path
                                        required property string comType
                                        required property bool processed
                                        required property bool selected

                                        width: ListView.view.width
                                        height: 56
                                        radius: 8
                                        color: processed ? "#0f3d2e" : (colors.graphBg || "#0f172a")
                                        border.color: colors.border || "#334155"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 10

                                            CheckBox {
                                                checked: selected
                                                enabled: !processed
                                                onToggled: bmsImportLogsModel.setProperty(index, "selected", checked)
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Text {
                                                    text: name + " [" + comType.toUpperCase() + "]"
                                                    color: colors.text || "#e2e8f0"
                                                    font.pixelSize: 13
                                                    font.bold: true
                                                    elide: Text.ElideMiddle
                                                    Layout.fillWidth: true
                                                }
                                                Text {
                                                    text: path
                                                    color: colors.textSecondary || "#94a3b8"
                                                    font.pixelSize: 11
                                                    elide: Text.ElideMiddle
                                                    Layout.fillWidth: true
                                                }
                                            }

                                            Rectangle {
                                                radius: 10
                                                color: processed ? "#22c55e" : "#475569"
                                                implicitWidth: processed ? 96 : 84
                                                implicitHeight: 24
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: processed ? "procesado" : "pendiente"
                                                    color: "#ffffff"
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 12
                        contentHeight: bmsCol.height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ColumnLayout {
                            id: bmsCol
                            width: parent.width
                            spacing: 12

                            // Header
                            Row {
                                spacing: 12
                                Text {
                                    text: "⚡ BMS Dashboard"
                                    color: colors.text || "#e2e8f0"
                                    font.pixelSize: 18; font.bold: true
                                }
                                Text {
                                    text: panel.comSubtype === "com15" ? "(COM15 — Monitoring)" : "(COM14 — Step Current)"
                                    color: colors.textSecondary || "#94a3b8"
                                    font.pixelSize: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 42; radius: 8
                                    color: bmsParseMA.containsMouse ? (colors.accent || "#06b6d4") : (colors.primary || "#7c3aed")
                                    Behavior on color { ColorAnimation { duration: 150 } }

                                    Row {
                                        anchors.centerIn: parent; spacing: 8
                                        Image {
                                            source: iconSource("fa5s.database", "#ffffff", 14)
                                            sourceSize: Qt.size(14, 14); smooth: true
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: tr("bms_parse_log")
                                            color: "#ffffff"; font.pixelSize: 14; font.bold: true
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                    MouseArea {
                                        id: bmsParseMA; anchors.fill: parent; hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var result = bmsContainer.parseCurrent()
                                            if (result) {
                                                bmsStatusText.text = result.error === "already_processed"
                                                    ? "✓ Log ya procesado — datos cargados desde BD"
                                                    : result.error !== ""
                                                        ? "✗ Error: " + result.error
                                                        : "✓ " + result.rows + " registros insertados correctamente"
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 260
                                    height: 42; radius: 8
                                    color: bmsFolderMA.containsMouse ? (colors.hover || "#334155") : (colors.surface || "#282840")
                                    border.color: colors.border || "#334155"
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: 150 } }

                                    Row {
                                        anchors.centerIn: parent; spacing: 8
                                        Image {
                                            source: iconSource("fa5s.folder-open", colors.text || "#e2e8f0", 14)
                                            sourceSize: Qt.size(14, 14); smooth: true
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: "Seleccionar carpeta/logs"
                                            color: colors.text || "#e2e8f0"
                                            font.pixelSize: 13; font.bold: true
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                    MouseArea {
                                        id: bmsFolderMA; anchors.fill: parent; hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: bmsFolderDialog.open()
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                visible: bmsContainer.selectedLogsFolder !== ""
                                text: "Carpeta seleccionada: " + bmsContainer.selectedLogsFolder + " | " + bmsContainer.selectedLogsSummary
                                color: colors.textSecondary || "#94a3b8"
                                font.pixelSize: 12
                                wrapMode: Text.WrapAnywhere
                            }

                            // Status line
                            Text {
                                id: bmsStatusText
                                text: ""
                                color: colors.textSecondary || "#94a3b8"
                                font.pixelSize: 12
                                visible: text !== ""
                            }


                            // ── Summary stats ──
                            Row {
                                spacing: 16
                                visible: bmsContainer.dbReady && (bmsContainer.totalC2c > 0 || bmsContainer.totalP2c > 0)
                                Repeater {
                                    model: [
                                        { label: "Eventos C2C", value: bmsContainer.totalC2c, color: "#3b82f6" },
                                        { label: "Eventos P2C", value: bmsContainer.totalP2c, color: "#22c55e" }
                                    ]
                                    Row {
                                        required property var modelData
                                        spacing: 6
                                        Rectangle {
                                            width: 8; height: 8; radius: 4
                                            color: modelData.color
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: modelData.label + ": " + modelData.value
                                            color: colors.textSecondary || "#94a3b8"
                                            font.pixelSize: 12
                                        }
                                    }
                                }
                            }

                            // ── Tabla de franjas (logs/reports o periodos auto) ──
                            // selectedPeriods + franjaSource declared on bmsContainer.
                            ListModel { id: periodsModel }

                            function _rebuildSelectedPeriods() {
                                var sel = []
                                for (var j = 0; j < periodsModel.count; j++) {
                                    var it = periodsModel.get(j)
                                    if (it.checked && it.start && it.end)
                                        sel.push({start: it.start, end: it.end})
                                }
                                bmsContainer.selectedPeriods = sel
                            }

                            function _durationSecs(startStr, endStr) {
                                if (!startStr || !endStr) return 0
                                var s = Date.parse(startStr.replace(" ", "T"))
                                var e = Date.parse(endStr.replace(" ", "T"))
                                if (isNaN(s) || isNaN(e)) return 0
                                return Math.max(0, Math.floor((e - s) / 1000))
                            }

                            function refreshPeriodsTable() {
                                periodsModel.clear()
                                if (bmsContainer.franjaSource === "auto") {
                                    var periods = bmsManager.queryAcquisitionPeriods()
                                    for (var i = 0; i < periods.length; i++) {
                                        periodsModel.append({
                                            checked: true,
                                            label: "Periodo " + (i + 1),
                                            com_type: "auto",
                                            start: periods[i].start,
                                            end: periods[i].end,
                                            n_samples: periods[i].n_samples,
                                            duration_s: periods[i].duration_s
                                        })
                                    }
                                } else {
                                    // Por logs/reports — fuente preferida
                                    var reports = bmsManager.listReports()
                                    for (var k = 0; k < reports.length; k++) {
                                        var r = reports[k]
                                        var ct = r.com_type || ""
                                        // Aplica filtros por tipo
                                        if (ct === "com14" && !bmsContainer.showCom14) continue
                                        if (ct === "com15" && !bmsContainer.showCom15) continue
                                        periodsModel.append({
                                            checked: true,
                                            label: r.name || ("report #" + r.id),
                                            com_type: ct,
                                            start: r.t_start || "",
                                            end: r.t_end || "",
                                            n_samples: r.sample_count || 0,
                                            duration_s: _durationSecs(r.t_start, r.t_end)
                                        })
                                    }
                                }
                                _rebuildSelectedPeriods()
                            }

                            // Llamar al refrescar dashboard
                            Connections {
                                target: bmsContainer
                                function onDbReadyChanged() { if (bmsContainer.dbReady) bmsCol.refreshPeriodsTable() }
                            }
                            Component.onCompleted: if (bmsContainer.dbReady) bmsCol.refreshPeriodsTable()

                            // ── Source toggle (logs/reports vs auto-detect) ──
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text {
                                    text: "Franjas:"; color: colors.text || "#e2e8f0"
                                    font.pixelSize: 12; font.bold: true
                                }
                                Repeater {
                                    model: [
                                        { key: "reports", label: "Por logs (reports)" },
                                        { key: "auto",    label: "Por periodos auto" }
                                    ]
                                    Rectangle {
                                        required property var modelData
                                        property bool active: bmsContainer.franjaSource === modelData.key
                                        Layout.preferredHeight: 26
                                        Layout.preferredWidth: srcLbl.implicitWidth + 24
                                        radius: 13
                                        color: active
                                            ? (colors.accent || "#06b6d4") + "30"
                                            : (srcMa.containsMouse ? (colors.hover || "#334155") : "transparent")
                                        border.color: active
                                            ? (colors.accent || "#06b6d4")
                                            : (colors.border || "#334155")
                                        border.width: 1
                                        Text {
                                            id: srcLbl
                                            anchors.centerIn: parent
                                            text: modelData.label
                                            color: active
                                                ? (colors.accent || "#06b6d4")
                                                : (colors.textSecondary || "#94a3b8")
                                            font.pixelSize: 11; font.bold: active
                                        }
                                        MouseArea {
                                            id: srcMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (bmsContainer.franjaSource !== modelData.key) {
                                                    bmsContainer.franjaSource = modelData.key
                                                    bmsCol.refreshPeriodsTable()
                                                }
                                            }
                                        }
                                    }
                                }
                                // ── Type filters (only for "reports" source) ──
                                Repeater {
                                    model: [
                                        { key: "com15", label: "COM15", color: "#06b6d4" },
                                        { key: "com14", label: "COM14", color: "#a78bfa" }
                                    ]
                                    Rectangle {
                                        required property var modelData
                                        property bool active: modelData.key === "com15"
                                            ? bmsContainer.showCom15
                                            : bmsContainer.showCom14
                                        visible: bmsContainer.franjaSource === "reports"
                                        Layout.preferredHeight: 26
                                        Layout.preferredWidth: typeLbl.implicitWidth + 38
                                        radius: 13
                                        color: active
                                            ? modelData.color + "30"
                                            : (typeMa.containsMouse ? (colors.hover || "#334155") : "transparent")
                                        border.color: active
                                            ? modelData.color
                                            : (colors.border || "#334155")
                                        border.width: 1
                                        Row {
                                            anchors.centerIn: parent; spacing: 6
                                            // Visual checkbox
                                            Rectangle {
                                                width: 12; height: 12; radius: 2
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: active ? modelData.color : "transparent"
                                                border.color: active ? modelData.color : (colors.textSecondary || "#94a3b8")
                                                border.width: 1.5
                                                Text {
                                                    anchors.centerIn: parent
                                                    visible: active
                                                    text: "\u2713"  // ✓
                                                    color: "#ffffff"
                                                    font.pixelSize: 10; font.bold: true
                                                }
                                            }
                                            Text {
                                                id: typeLbl
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: modelData.label
                                                color: active ? modelData.color : (colors.textSecondary || "#94a3b8")
                                                font.pixelSize: 11; font.bold: active
                                            }
                                        }
                                        MouseArea {
                                            id: typeMa
                                            anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (modelData.key === "com15")
                                                    bmsContainer.showCom15 = !bmsContainer.showCom15
                                                else
                                                    bmsContainer.showCom14 = !bmsContainer.showCom14
                                                // Evita esconder ambos a la vez
                                                if (!bmsContainer.showCom14 && !bmsContainer.showCom15) {
                                                    if (modelData.key === "com15") bmsContainer.showCom14 = true
                                                    else bmsContainer.showCom15 = true
                                                }
                                                bmsCol.refreshPeriodsTable()
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Quick "Todos / Ninguno"
                                Rectangle {
                                    Layout.preferredHeight: 26
                                    Layout.preferredWidth: 80
                                    radius: 6
                                    color: allMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                    border.color: colors.border || "#334155"; border.width: 1
                                    visible: periodsModel.count > 0
                                    Text {
                                        anchors.centerIn: parent; text: "Todos"
                                        color: colors.text || "#e2e8f0"; font.pixelSize: 11
                                    }
                                    MouseArea {
                                        id: allMa
                                        anchors.fill: parent; hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            for (var i = 0; i < periodsModel.count; i++)
                                                periodsModel.setProperty(i, "checked", true)
                                            _rebuildSelectedPeriods()
                                        }
                                    }
                                }
                                Rectangle {
                                    Layout.preferredHeight: 26
                                    Layout.preferredWidth: 80
                                    radius: 6
                                    color: noneMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                    border.color: colors.border || "#334155"; border.width: 1
                                    visible: periodsModel.count > 0
                                    Text {
                                        anchors.centerIn: parent; text: "Ninguno"
                                        color: colors.text || "#e2e8f0"; font.pixelSize: 11
                                    }
                                    MouseArea {
                                        id: noneMa
                                        anchors.fill: parent; hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            for (var i = 0; i < periodsModel.count; i++)
                                                periodsModel.setProperty(i, "checked", false)
                                            _rebuildSelectedPeriods()
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(320, 40 + periodsModel.count * 28)
                                radius: 8
                                color: (colors.surface || "#282840") + "80"
                                border.color: colors.border || "#334155"
                                visible: periodsModel.count > 0

                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 8; spacing: 2

                                    // Header row
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Item { Layout.preferredWidth: 30 }   // checkbox
                                        Text {
                                            text: bmsContainer.franjaSource === "reports" ? "Log / Report" : "Periodo"
                                            font.bold: true; color: colors.text || "#e2e8f0"
                                            Layout.fillWidth: true
                                        }
                                        Text { text: "Tipo"; font.bold: true; color: colors.text || "#e2e8f0"; Layout.preferredWidth: 70 }
                                        Text { text: "Inicio"; font.bold: true; color: colors.text || "#e2e8f0"; Layout.preferredWidth: 140 }
                                        Text { text: "Fin"; font.bold: true; color: colors.text || "#e2e8f0"; Layout.preferredWidth: 140 }
                                        Text { text: "Duración"; font.bold: true; color: colors.text || "#e2e8f0"; Layout.preferredWidth: 90 }
                                        Text { text: "Muestras"; font.bold: true; color: colors.text || "#e2e8f0"; Layout.preferredWidth: 80 }
                                    }

                                    // Body (scrollable)
                                    ListView {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        clip: true
                                        spacing: 0
                                        model: periodsModel
                                        delegate: RowLayout {
                                            width: ListView.view ? ListView.view.width : 0
                                            spacing: 8
                                            CheckBox {
                                                Layout.preferredWidth: 30
                                                checked: model.checked
                                                onCheckedChanged: {
                                                    periodsModel.setProperty(index, "checked", checked)
                                                    var sel = []
                                                    for (var j = 0; j < periodsModel.count; j++) {
                                                        var it = periodsModel.get(j)
                                                        if (it.checked && it.start && it.end)
                                                            sel.push({start: it.start, end: it.end})
                                                    }
                                                    bmsContainer.selectedPeriods = sel
                                                }
                                            }
                                            Text {
                                                text: model.label
                                                color: colors.text || "#e2e8f0"
                                                font.pixelSize: 11
                                                font.family: "Consolas"
                                                elide: Text.ElideMiddle
                                                Layout.fillWidth: true
                                            }
                                            Rectangle {
                                                Layout.preferredWidth: 70; Layout.preferredHeight: 18
                                                radius: 9; visible: model.com_type !== ""
                                                color: model.com_type === "com15" ? "#06b6d422"
                                                     : model.com_type === "com14" ? "#10b98122"
                                                     : "#94a3b822"
                                                border.color: model.com_type === "com15" ? "#06b6d4"
                                                            : model.com_type === "com14" ? "#10b981"
                                                            : "#94a3b8"
                                                border.width: 1
                                                Text {
                                                    anchors.centerIn: parent; text: model.com_type
                                                    font.pixelSize: 9; font.bold: true
                                                    color: model.com_type === "com15" ? "#06b6d4"
                                                         : model.com_type === "com14" ? "#10b981"
                                                         : "#94a3b8"
                                                }
                                            }
                                            Text { text: model.start; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 11; Layout.preferredWidth: 140 }
                                            Text { text: model.end; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 11; Layout.preferredWidth: 140 }
                                            Text {
                                                text: {
                                                    var d = model.duration_s
                                                    if (!d) return "—"
                                                    var h = Math.floor(d/3600)
                                                    var m = Math.floor((d%3600)/60)
                                                    var s = Math.floor(d%60)
                                                    return h+"h "+m+"m "+s+"s"
                                                }
                                                color: colors.textSecondary || "#94a3b8"
                                                font.pixelSize: 11
                                                Layout.preferredWidth: 90
                                            }
                                            Text {
                                                text: model.n_samples ? model.n_samples.toString() : "—"
                                                color: colors.textSecondary || "#94a3b8"
                                                font.pixelSize: 11
                                                Layout.preferredWidth: 80
                                            }
                                        }
                                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                                    }
                                }
                            }

                            // ── SOH Overview ──
                            Rectangle {
                                Layout.fillWidth: true
                                height: 210; radius: 8
                                color: (colors.surface || "#282840") + "80"
                                border.color: colors.border || "#334155"
                                visible: bmsContainer.dbReady &&
                                         bmsContainer.sohData &&
                                         bmsContainer.sohData.series &&
                                         bmsContainer.sohData.series.length > 0 &&
                                         bmsContainer.sohData.series[0].y &&
                                         bmsContainer.sohData.series[0].y.length >= 2

                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 4

                                    Text {
                                        text: "SOH R / SOH C vs Tiempo (batería)"
                                        color: colors.accent || "#06b6d4"
                                        font.pixelSize: 14; font.bold: true
                                    }

                                    // Empty state
                                    Text {
                                        visible: !bmsContainer.sohData ||
                                                 !bmsContainer.sohData.series ||
                                                 bmsContainer.sohData.series.length === 0 ||
                                                 !bmsContainer.sohData.series[0].y ||
                                                 (bmsContainer.sohData.series[0].y.length < 2)
                                        text: "Sin datos de parámetros — procesa el log con el botón de arriba"
                                        color: colors.textSecondary || "#94a3b8"
                                        font.pixelSize: 12
                                        Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                                        Layout.fillHeight: true
                                    }

                                    Components.LineChartCanvas {
                                        id: bmsSohCanvas
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        visible: bmsContainer.sohData &&
                                                 bmsContainer.sohData.series &&
                                                 bmsContainer.sohData.series.length > 0 &&
                                                 bmsContainer.sohData.series[0].y &&
                                                 bmsContainer.sohData.series[0].y.length >= 2
                                        series: (bmsContainer.sohData && bmsContainer.sohData.series) ? bmsContainer.sohData.series : []
                                        seriesColors: ["#ef4444", "#3b82f6"]
                                        borderColor: colors.border || "#334155"
                                        textColor: colors.text || "#e2e8f0"
                                        textSecondaryColor: colors.textSecondary || "#94a3b8"
                                        yLabelSuffix: "%"
                                        yLabelDecimals: 0
                                        clampY: true
                                        yMinClamp: 0
                                        yMaxClamp: 100
                                        yPadding: 5
                                    }
                                }
                            }

                            // ── Balancing Histogram ──
                            Rectangle {
                                Layout.fillWidth: true
                                height: 190; radius: 8
                                color: (colors.surface || "#282840") + "80"
                                border.color: colors.border || "#334155"
                                visible: bmsContainer.dbReady && (bmsContainer.totalC2c > 0 || bmsContainer.totalP2c > 0)

                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 4

                                    Text {
                                        text: "C2C & P2C Balanceo por Celda"
                                        color: colors.accent || "#06b6d4"
                                        font.pixelSize: 14; font.bold: true
                                    }

                                    Text {
                                        visible: bmsContainer.totalC2c === 0 && bmsContainer.totalP2c === 0
                                        text: "Sin eventos de balanceo registrados"
                                        color: colors.textSecondary || "#94a3b8"
                                        font.pixelSize: 12
                                        Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                                        Layout.fillHeight: true
                                    }

                                    Canvas {
                                        id: bmsBalHistCanvas
                                        Layout.fillWidth: true; Layout.fillHeight: true
                                        visible: bmsContainer.totalC2c > 0 || bmsContainer.totalP2c > 0
                                        onVisibleChanged: if (visible) requestPaint()
                                        onPaint: {
                                            var ctx = getContext("2d")
                                            var w = width, h = height
                                            ctx.clearRect(0, 0, w, h)
                                            if (!bmsContainer.balancingData) return

                                            var c2ci = bmsContainer.balancingData.c2c_inj || []
                                            var c2cs = bmsContainer.balancingData.c2c_sink || []
                                            var p2ci = bmsContainer.balancingData.p2c_inj || []
                                            var pad = { l: 35, r: 10, t: 22, b: 22 }
                                            var pw = w - pad.l - pad.r
                                            var ph = h - pad.t - pad.b

                                            // Find max
                                            var yMax = 1
                                            for (var i = 0; i < 24; i++) {
                                                yMax = Math.max(yMax, (c2ci[i] || 0), (c2cs[i] || 0), (p2ci[i] || 0))
                                            }

                                            // Y-axis gridlines + labels
                                            ctx.strokeStyle = (colors.border || "#334155") + "60"
                                            ctx.lineWidth = 0.5
                                            var ySteps = [0, Math.round(yMax / 2), yMax]
                                            for (var gi = 0; gi < ySteps.length; gi++) {
                                                var gy = pad.t + ph * (1 - ySteps[gi] / yMax)
                                                ctx.beginPath(); ctx.moveTo(pad.l, gy); ctx.lineTo(pad.l + pw, gy); ctx.stroke()
                                                ctx.fillStyle = colors.textSecondary || "#94a3b8"
                                                ctx.font = "9px sans-serif"
                                                ctx.textAlign = "right"
                                                ctx.fillText(ySteps[gi].toString(), pad.l - 3, gy + 3)
                                            }
                                            ctx.textAlign = "start"

                                            var barW = pw / 24 / 3.8
                                            for (i = 0; i < 24; i++) {
                                                var cx = pad.l + (i + 0.5) / 24 * pw

                                                // C2C injected (blue)
                                                var h1 = ((c2ci[i] || 0) / yMax) * ph
                                                ctx.fillStyle = "#3b82f6cc"
                                                ctx.fillRect(cx - barW * 1.5, pad.t + ph - h1, barW, Math.max(h1, 0))

                                                // C2C sinked (red)
                                                var h2 = ((c2cs[i] || 0) / yMax) * ph
                                                ctx.fillStyle = "#ef4444cc"
                                                ctx.fillRect(cx - barW * 0.5, pad.t + ph - h2, barW, Math.max(h2, 0))

                                                // P2C injected (green)
                                                var h3 = ((p2ci[i] || 0) / yMax) * ph
                                                ctx.fillStyle = "#22c55ecc"
                                                ctx.fillRect(cx + barW * 0.5, pad.t + ph - h3, barW, Math.max(h3, 0))

                                                // Cell labels
                                                ctx.fillStyle = colors.textSecondary || "#94a3b8"
                                                ctx.font = "9px sans-serif"
                                                ctx.textAlign = "center"
                                                ctx.fillText((i + 1).toString(), cx, pad.t + ph + 14)
                                            }
                                            ctx.textAlign = "start"

                                            // Legend
                                            var lx = pad.l + 5, ly = 4
                                            var labels = ["C2C Inj", "C2C Sink", "P2C Inj"]
                                            var cols = ["#3b82f6", "#ef4444", "#22c55e"]
                                            for (i = 0; i < 3; i++) {
                                                ctx.fillStyle = cols[i]
                                                ctx.fillRect(lx + i * 80, ly, 12, 10)
                                                ctx.fillStyle = colors.text || "#e2e8f0"
                                                ctx.font = "10px sans-serif"
                                                ctx.fillText(labels[i], lx + i * 80 + 15, ly + 9)
                                            }
                                        }

                                        Connections {
                                            target: bmsContainer
                                            function onBalancingDataChanged() { bmsBalHistCanvas.requestPaint() }
                                        }
                                    }
                                }
                            }

                            // ── Cell Group Selector ──
                            Row {
                                spacing: 8
                                visible: bmsContainer.dbReady
                                Text {
                                    text: "Grupo de Celdas:"
                                    color: colors.text || "#e2e8f0"
                                    font.pixelSize: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Repeater {
                                    model: ["1-8", "9-16", "17-24"]
                                    Rectangle {
                                        required property string modelData
                                        required property int index
                                        width: 60; height: 28; radius: 6
                                        color: bmsContainer.selectedCellGroup === modelData
                                            ? (colors.accent || "#06b6d4") + "40"
                                            : cgMA.containsMouse ? (colors.hover || "#334155") : "transparent"
                                        border.color: bmsContainer.selectedCellGroup === modelData
                                            ? (colors.accent || "#06b6d4") : (colors.border || "#334155")

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData
                                            color: bmsContainer.selectedCellGroup === modelData
                                                ? (colors.accent || "#06b6d4") : (colors.text || "#e2e8f0")
                                            font.pixelSize: 12
                                        }
                                        MouseArea {
                                            id: cgMA; anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: bmsContainer.selectedCellGroup = modelData
                                        }
                                    }
                                }
                            }

                            // ── Impedance per Cell (R0 + R filtered) ──
                            Rectangle {
                                Layout.fillWidth: true
                                height: 200; radius: 8
                                color: (colors.surface || "#282840") + "80"
                                border.color: colors.border || "#334155"
                                visible: bmsContainer.dbReady &&
                                         bmsContainer.impedanceData &&
                                         bmsContainer.impedanceData.series &&
                                         bmsContainer.impedanceData.series.length > 0

                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 4

                                    Text {
                                        text: "Impedancia R0+R Filtrada — Celdas " + bmsContainer.selectedCellGroup + " (mΩ)"
                                        color: colors.accent || "#06b6d4"
                                        font.pixelSize: 14; font.bold: true
                                    }

                                    Text {
                                        visible: !bmsContainer.impedanceData ||
                                                 !bmsContainer.impedanceData.series ||
                                                 bmsContainer.impedanceData.series.length === 0
                                        text: "Sin datos de impedancia — procesa el log con el botón de arriba"
                                        color: colors.textSecondary || "#94a3b8"
                                        font.pixelSize: 12
                                        Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                                        Layout.fillHeight: true
                                    }

                                    Components.LineChartCanvas {
                                        id: bmsImpedCanvas
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        visible: bmsContainer.impedanceData &&
                                                 bmsContainer.impedanceData.series &&
                                                 bmsContainer.impedanceData.series.length > 0
                                        series: (bmsContainer.impedanceData && bmsContainer.impedanceData.series)
                                            ? bmsContainer.impedanceData.series : []
                                        seriesColors: [
                                            "#ef4444", "#f97316", "#eab308", "#22c55e",
                                            "#06b6d4", "#3b82f6", "#8b5cf6", "#ec4899"
                                        ]
                                        borderColor: colors.border || "#334155"
                                        textColor: colors.text || "#e2e8f0"
                                        textSecondaryColor: colors.textSecondary || "#94a3b8"
                                        yLabelSuffix: ""
                                        yLabelDecimals: 0
                                        clampY: true
                                        yMinClamp: 0
                                        yMaxClamp: 999999
                                        relativePadding: true
                                        yPaddingFactor: 0.1
                                        skipNonPositive: true
                                        lineWidth: 1.5
                                        legendStep: 52
                                        legendFontSize: 9
                                    }
                                }
                            }

                            // ── Recalibration Charts ──
                            Rectangle {
                                Layout.fillWidth: true
                                height: 230; radius: 8
                                color: (colors.surface || "#282840") + "80"
                                border.color: colors.border || "#334155"
                                visible: bmsContainer.dbReady &&
                                         bmsContainer.recalData &&
                                         bmsContainer.recalData.v_cell &&
                                         bmsContainer.recalData.v_cell.length > 0

                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 4

                                    Text {
                                        text: "Recalibración — V_Cell real vs V_target estimado (mV) por Celda"
                                        color: colors.accent || "#06b6d4"
                                        font.pixelSize: 13; font.bold: true
                                    }

                                    Canvas {
                                        id: recalVCanvas
                                        Layout.fillWidth: true; Layout.fillHeight: true
                                        visible: bmsContainer.recalData && bmsContainer.recalData.v_cell && bmsContainer.recalData.v_cell.length > 0
                                        onVisibleChanged: if (visible) requestPaint()
                                        onPaint: {
                                            var ctx = getContext("2d")
                                            var w = width, h = height
                                            ctx.clearRect(0, 0, w, h)
                                            var d = bmsContainer.recalData
                                            if (!d || !d.v_cell || d.v_cell.length === 0) return
                                            var vArr = d.v_cell, vtArr = d.vt_estim
                                            var pad = { l: 48, r: 12, t: 20, b: 22 }
                                            var pw = w - pad.l - pad.r, ph = h - pad.t - pad.b
                                            // Auto-scale centered on data range
                                            var yMin = Infinity, yMax = -Infinity
                                            for (var i = 0; i < 24; i++) {
                                                yMin = Math.min(yMin, vArr[i], vtArr[i])
                                                yMax = Math.max(yMax, vArr[i], vtArr[i])
                                            }
                                            var mg = (yMax - yMin) * 0.08 || 50
                                            yMin = Math.floor((yMin - mg) / 50) * 50
                                            yMax = Math.ceil((yMax + mg) / 50) * 50
                                            var yRange = yMax - yMin
                                            // Grid: 4 horizontal lines
                                            ctx.strokeStyle = "#334155"; ctx.lineWidth = 0.5
                                            ctx.fillStyle = "#94a3b8"; ctx.font = "9px sans-serif"; ctx.textAlign = "right"
                                            for (var g = 0; g <= 4; g++) {
                                                var gy = pad.t + ph * g / 4
                                                var gv = yMax - yRange * g / 4
                                                ctx.beginPath(); ctx.moveTo(pad.l, gy); ctx.lineTo(pad.l + pw, gy); ctx.stroke()
                                                ctx.fillText(Math.round(gv), pad.l - 3, gy + 3)
                                            }
                                            ctx.textAlign = "center"
                                            var bw = pw / 24 / 2.4
                                            for (i = 0; i < 24; i++) {
                                                var cx = pad.l + (i + 0.5) / 24 * pw
                                                var hv = (vArr[i] - yMin) / yRange * ph
                                                ctx.fillStyle = "#3b82f6cc"
                                                ctx.fillRect(cx - bw, pad.t + ph - hv, bw, Math.max(hv, 0))
                                                var hvt = (vtArr[i] - yMin) / yRange * ph
                                                ctx.fillStyle = "#f97316cc"
                                                ctx.fillRect(cx, pad.t + ph - hvt, bw, Math.max(hvt, 0))
                                                ctx.fillStyle = "#94a3b8"; ctx.font = "8px sans-serif"
                                                ctx.fillText(i + 1, cx, pad.t + ph + 14)
                                            }
                                            // Legend
                                            ctx.textAlign = "left"
                                            ctx.fillStyle = "#3b82f6"; ctx.fillRect(pad.l, 5, 12, 9)
                                            ctx.fillStyle = "#e2e8f0"; ctx.font = "10px sans-serif"
                                            ctx.fillText("V_Cell", pad.l + 16, 13)
                                            ctx.fillStyle = "#f97316"; ctx.fillRect(pad.l + 70, 5, 12, 9)
                                            ctx.fillStyle = "#e2e8f0"
                                            ctx.fillText("V_target", pad.l + 86, 13)
                                        }
                                        Connections {
                                            target: bmsContainer
                                            function onRecalDataChanged() { recalVCanvas.requestPaint() }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 230; radius: 8
                                color: (colors.surface || "#282840") + "80"
                                border.color: colors.border || "#334155"
                                visible: bmsContainer.dbReady &&
                                         bmsContainer.recalData &&
                                         bmsContainer.recalData.initial_soc &&
                                         bmsContainer.recalData.initial_soc.length > 0

                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 4

                                    Text {
                                        text: "Recalibración — SOC Inicial vs SOC Recalibrado (%) por Celda"
                                        color: colors.accent || "#06b6d4"
                                        font.pixelSize: 13; font.bold: true
                                    }

                                    Canvas {
                                        id: recalSocCanvas
                                        Layout.fillWidth: true; Layout.fillHeight: true
                                        visible: bmsContainer.recalData && bmsContainer.recalData.initial_soc && bmsContainer.recalData.initial_soc.length > 0
                                        onVisibleChanged: if (visible) requestPaint()
                                        onPaint: {
                                            var ctx = getContext("2d")
                                            var w = width, h = height
                                            ctx.clearRect(0, 0, w, h)
                                            var d = bmsContainer.recalData
                                            if (!d || !d.initial_soc || d.initial_soc.length === 0) return
                                            var siArr = d.initial_soc, srArr = d.recal_soc
                                            var pad = { l: 48, r: 12, t: 20, b: 22 }
                                            var pw = w - pad.l - pad.r, ph = h - pad.t - pad.b
                                            // Auto-scale — include 0 as baseline
                                            var yMin = 0, yMax = 0
                                            for (var i = 0; i < 24; i++) {
                                                yMin = Math.min(yMin, siArr[i], srArr[i])
                                                yMax = Math.max(yMax, siArr[i], srArr[i])
                                            }
                                            var mg = (yMax - yMin) * 0.08 || 10
                                            yMin = Math.floor((yMin - mg) / 25) * 25
                                            yMax = Math.ceil((yMax + mg) / 25) * 25
                                            var yRange = yMax - yMin
                                            // Baseline at y=0
                                            var y0 = pad.t + ph * (1 - (0 - yMin) / yRange)
                                            // Grid
                                            ctx.strokeStyle = "#334155"; ctx.lineWidth = 0.5
                                            ctx.fillStyle = "#94a3b8"; ctx.font = "9px sans-serif"; ctx.textAlign = "right"
                                            for (var g = 0; g <= 4; g++) {
                                                var gy = pad.t + ph * g / 4
                                                var gv = yMax - yRange * g / 4
                                                ctx.beginPath(); ctx.moveTo(pad.l, gy); ctx.lineTo(pad.l + pw, gy); ctx.stroke()
                                                ctx.fillText(Math.round(gv) + "%", pad.l - 3, gy + 3)
                                            }
                                            // Zero baseline emphasized
                                            ctx.strokeStyle = "#64748b"; ctx.lineWidth = 1
                                            ctx.beginPath(); ctx.moveTo(pad.l, y0); ctx.lineTo(pad.l + pw, y0); ctx.stroke()
                                            ctx.textAlign = "center"
                                            var bw = pw / 24 / 2.4
                                            for (i = 0; i < 24; i++) {
                                                var cx = pad.l + (i + 0.5) / 24 * pw
                                                // Initial SOC bar (green) — from 0 upward or downward
                                                var viVal = siArr[i]
                                                var yi = pad.t + ph * (1 - (viVal - yMin) / yRange)
                                                ctx.fillStyle = "#22c55ecc"
                                                ctx.fillRect(cx - bw, Math.min(y0, yi), bw, Math.abs(y0 - yi))
                                                // Recal SOC bar (red)
                                                var vrVal = srArr[i]
                                                var yr = pad.t + ph * (1 - (vrVal - yMin) / yRange)
                                                ctx.fillStyle = "#ef4444cc"
                                                ctx.fillRect(cx, Math.min(y0, yr), bw, Math.abs(y0 - yr))
                                                // Cell index label — always at bottom
                                                ctx.fillStyle = "#94a3b8"; ctx.font = "8px sans-serif"
                                                ctx.fillText(i + 1, cx, pad.t + ph + 14)
                                            }
                                            // Legend
                                            ctx.textAlign = "left"
                                            ctx.fillStyle = "#22c55e"; ctx.fillRect(pad.l, 5, 12, 9)
                                            ctx.fillStyle = "#e2e8f0"; ctx.font = "10px sans-serif"
                                            ctx.fillText("SOC Inicial", pad.l + 16, 13)
                                            ctx.fillStyle = "#ef4444"; ctx.fillRect(pad.l + 88, 5, 12, 9)
                                            ctx.fillStyle = "#e2e8f0"
                                            ctx.fillText("SOC Recalibrado", pad.l + 104, 13)
                                        }
                                        Connections {
                                            target: bmsContainer
                                            function onRecalDataChanged() { recalSocCanvas.requestPaint() }
                                        }
                                    }
                                }
                            }

                            // ── COM14 System Timeline ──
                            Rectangle {
                                Layout.fillWidth: true
                                height: 180; radius: 8
                                color: (colors.surface || "#282840") + "80"
                                border.color: colors.border || "#334155"
                                visible: bmsContainer.dbReady &&
                                         bmsContainer.timelineData &&
                                         bmsContainer.timelineData.events &&
                                         bmsContainer.timelineData.events.length > 0

                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 4

                                    Text {
                                        text: {
                                            if (!bmsContainer.timelineData || !bmsContainer.timelineData.events)
                                                return "Cronología de Estados (COM14)"
                                            var n = bmsContainer.timelineData.events.length
                                            return "Cronología de Estados del Sistema (COM14) — " + n + " transiciones"
                                        }
                                        color: colors.accent || "#06b6d4"
                                        font.pixelSize: 13; font.bold: true
                                    }

                                    Canvas {
                                        id: timelineCanvas
                                        Layout.fillWidth: true; Layout.fillHeight: true
                                        visible: bmsContainer.timelineData && bmsContainer.timelineData.events && bmsContainer.timelineData.events.length > 0
                                        onVisibleChanged: if (visible) requestPaint()
                                        onPaint: {
                                            var ctx = getContext("2d")
                                            ctx.clearRect(0, 0, width, height)
                                            var d = bmsContainer.timelineData
                                            if (!d || !d.events || d.events.length === 0) return

                                            var pad = { l: 70, r: 20, t: 20, b: 28 }
                                            var pw = width - pad.l - pad.r
                                            var ph = height - pad.t - pad.b
                                            if (pw <= 0 || ph <= 0) return

                                            var tmin = d.t_min_ms
                                            var tmax = d.t_max_ms
                                            if (tmax <= tmin) tmax = tmin + 1000
                                            var span = tmax - tmin

                                            // Two rows: STATE (top), BALANCE (bottom)
                                            var rowH = ph / 2
                                            var rowPad = 8
                                            var y_state = pad.t + rowPad
                                            var y_balance = pad.t + rowH + rowPad

                                            // Row labels
                                            ctx.fillStyle = "#e2e8f0"; ctx.font = "11px sans-serif"
                                            ctx.textAlign = "right"; ctx.textBaseline = "middle"
                                            ctx.fillText("Estado", pad.l - 8, y_state + (rowH - 2*rowPad) / 2)
                                            ctx.fillText("Balance", pad.l - 8, y_balance + (rowH - 2*rowPad) / 2)

                                            // Axis line
                                            ctx.strokeStyle = "#475569"; ctx.lineWidth = 1
                                            ctx.beginPath()
                                            ctx.moveTo(pad.l, pad.t + ph)
                                            ctx.lineTo(pad.l + pw, pad.t + ph)
                                            ctx.stroke()

                                            // Colors for each value
                                            function colorFor(type, value) {
                                                if (type === "STATE") {
                                                    if (value === "OPERATIONAL") return "#22c55e"
                                                    if (value === "STANDBY") return "#f59e0b"
                                                    if (value === "INITIALIZED") return "#3b82f6"
                                                    return "#64748b"
                                                } else {
                                                    if (value === "ENABLE") return "#06b6d4"
                                                    if (value === "DISABLE") return "#6b7280"
                                                    return "#64748b"
                                                }
                                            }

                                            // Build segments: for each type, sort events by time, draw spans
                                            function drawRow(type, yTop, rowHeight) {
                                                var segs = []
                                                for (var i = 0; i < d.events.length; i++) {
                                                    if (d.events[i].type === type) segs.push(d.events[i])
                                                }
                                                if (segs.length === 0) return
                                                for (var j = 0; j < segs.length; j++) {
                                                    var ev = segs[j]
                                                    var tStart = ev.ts_ms
                                                    var tEnd = (j + 1 < segs.length) ? segs[j + 1].ts_ms : tmax
                                                    var x1 = pad.l + ((tStart - tmin) / span) * pw
                                                    var x2 = pad.l + ((tEnd - tmin) / span) * pw
                                                    var w = Math.max(2, x2 - x1)
                                                    ctx.fillStyle = colorFor(type, ev.value)
                                                    ctx.fillRect(x1, yTop, w, rowHeight)
                                                    // Label if wide enough
                                                    if (w > 40) {
                                                        ctx.fillStyle = "#0f172a"
                                                        ctx.font = "10px sans-serif"
                                                        ctx.textAlign = "left"; ctx.textBaseline = "middle"
                                                        ctx.fillText(ev.value, x1 + 4, yTop + rowHeight / 2)
                                                    }
                                                }
                                            }

                                            var barH = rowH - 2 * rowPad
                                            drawRow("STATE", y_state, barH)
                                            drawRow("BALANCE", y_balance, barH)

                                            // Time axis labels (start, middle, end)
                                            ctx.fillStyle = "#94a3b8"; ctx.font = "9px sans-serif"
                                            ctx.textAlign = "left"; ctx.textBaseline = "top"
                                            function fmtTs(ms) {
                                                var dt = new Date(ms)
                                                var pad2 = function(n) { return (n < 10 ? "0" : "") + n }
                                                return dt.getFullYear() + "-" + pad2(dt.getMonth() + 1) + "-" + pad2(dt.getDate())
                                                       + " " + pad2(dt.getHours()) + ":" + pad2(dt.getMinutes())
                                            }
                                            ctx.fillText(fmtTs(tmin), pad.l, pad.t + ph + 4)
                                            ctx.textAlign = "center"
                                            ctx.fillText(fmtTs(tmin + span / 2), pad.l + pw / 2, pad.t + ph + 4)
                                            ctx.textAlign = "right"
                                            ctx.fillText(fmtTs(tmax), pad.l + pw, pad.t + ph + 4)
                                        }
                                        Connections {
                                            target: bmsContainer
                                            function onTimelineDataChanged() { timelineCanvas.requestPaint() }
                                        }
                                    }
                                }
                            }

                            // ── Export BMS Table ──
                            Row {
                                spacing: 8
                                visible: bmsContainer.dbReady

                                Text {
                                    text: "Exportar tabla:"
                                    color: colors.text || "#e2e8f0"
                                    font.pixelSize: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Repeater {
                                    model: ["soh", "cell_params", "balance_c2c", "balance_p2c", "step_current"]
                                    Rectangle {
                                        required property string modelData
                                        width: expBtnTxt.implicitWidth + 16; height: 26; radius: 6
                                        color: expBtnMA.containsMouse ? (colors.hover || "#334155") : (colors.surface || "#282840")
                                        border.color: colors.border || "#334155"

                                        Text {
                                            id: expBtnTxt; anchors.centerIn: parent
                                            text: modelData
                                            color: colors.text || "#e2e8f0"
                                            font.pixelSize: 11
                                        }
                                        MouseArea {
                                            id: expBtnMA; anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var logDir
                                                if (panel.bmsStandalone) {
                                                    logDir = panel.bmsStandaloneFolder.replace(/\\/g, "/")
                                                    if (logDir.charAt(logDir.length - 1) !== "/") logDir += "/"
                                                } else {
                                                    var meta = graphManager.getGraphMeta(panel.graphId)
                                                    logDir = meta.log_file.replace(/[^/\\]*$/, "")
                                                }
                                                bmsSaveTableCsvDialog.pendingTable = modelData
                                                bmsSaveTableCsvDialog.statusCallback = function(m) { bmsStatusText.text = m }
                                                bmsSaveTableCsvDialog.currentFolder = "file:///" + logDir
                                                bmsSaveTableCsvDialog.selectedFile = "file:///" + logDir + bmsManager.fileStemFor(modelData) + ".csv"
                                                bmsSaveTableCsvDialog.open()
                                            }
                                        }
                                    }
                                }
                            }

                            // Spacer
                            Item { Layout.fillHeight: true }
                        }
                    }
                }

                // ═══════════════════════════════════════
                //  ANÁLISIS COM15 (Tab 2) — replica mejorada de HMI.py
                // ═══════════════════════════════════════
                Rectangle {
                    id: bmsAnalysisContainer
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 8
                    color: colors.graphBg || "#0f172a"
                    clip: true
                    visible: panel.isBms && panel.bmsCurrentTab === 2 && panel.comSubtype === "com15"

                    // State
                    property int subTab: 0          // 0=SOH 1=Impedancia 2=EOC/EOD 3=SOC/Q 4=Balanceo
                    property int familyIndex: 0
                    property bool useTime: true      // false = usar índice (ciclos)
                    property string group: "1-8"
                    // Auto-cut lines on time gaps so franjas seleccionadas se vean separadas.
                    // 60 s ≈ típico inter-franja; 0 desactiva.
                    property real timeGapThreshold: 60
                    property var familyMeta: [
                        { label: "F1 SOH R y SOH C", subTab: 0, supportsTime: true,  supportsGroup: true,  defaultGroup: "1-8",
                          desc: "F1 · SOH por celda\n\nEstado de salud resistivo (SOH R) y capacitivo (SOH C) calculado por celda a partir de las medidas EOC/EOD.\n\nContiene 2 gráficas:\n  • SOH R (%) por celda — degradación resistiva\n  • SOH C (%) por celda — pérdida de capacidad\n\nUna línea por celda del grupo seleccionado (1-8, 9-16 o 17-24). Eje X conmutable Tiempo/Ciclos." },
                        { label: "F2 Impedancia R+R0", subTab: 1, supportsTime: true,  supportsGroup: true,  defaultGroup: "1-8",
                          desc: "F2 · Impedancia filtrada\n\nComponentes de la impedancia interna obtenidos por el filtro de Kalman del BMS.\n\nContiene 3 gráficas:\n  • R0 (mΩ) — resistencia óhmica instantánea\n  • R (mΩ) — resistencia de polarización\n  • R + R0 (mΩ) — impedancia total equivalente\n\nUna línea por celda del grupo seleccionado." },
                        { label: "F3 EOC/EOD Voltaje", subTab: 2, supportsTime: true,  supportsGroup: true,  defaultGroup: "1-8",
                          desc: "F3 · Eventos EOC / EOD (Voltaje)\n\nInstantáneas de tensión al final de carga (EOC) y al final de descarga (EOD) de cada celda.\n\nContiene 2 gráficas:\n  • Tensión celda (mV) — EOC y EOD superpuestos\n  • SOC (%) — porcentaje al final de carga/descarga\n\nÚtil para ver dispersión de celdas en los extremos del ciclo." },
                        { label: "F4 SOC EOC/EOD", subTab: 3, supportsTime: true,  supportsGroup: true,  defaultGroup: "1-8",
                          desc: "F4 · SOC y Carga\n\nEstado de carga y carga acumulada derivados del filtro del BMS.\n\nContiene 2 gráficas:\n  • SOC Inicial / Final (%) — soc_ini y soc_fin por celda\n  • Q filtrada (C) — carga acumulada estimada\n\nPermite comparar deriva de capacidad entre celdas del grupo." },
                        { label: "F5 Balanceo C2C/P2C", subTab: 4, supportsTime: false, supportsGroup: true,  defaultGroup: "1-8",
                          desc: "F5 · Balanceo\n\nHistograma agregado de eventos de balanceo celda-a-celda (C2C) y paquete-a-celda (P2C) para las 24 celdas del grupo.\n\nContiene 2 gráficas de barras + totales:\n  • C2C — Inyectado / Sinked por celda\n  • P2C — Inyectado por celda\n  • Totales del grupo y globales (Inj, Sink)\n\nEje X = identificador de celda (1-24). La opción Tiempo no aplica aquí." },
                        { label: "F6 SOH Bateria", subTab: 5, supportsTime: true,  supportsGroup: false, defaultGroup: "1-8",
                          desc: "F6 · SOH de la batería completa\n\nEvolución del SOH agregado de toda la batería (no por celda).\n\nContiene 1 gráfica:\n  • SOH_R (%) y SOH_C (%) superpuestos en el tiempo\n\nEl valor instantáneo más reciente se muestra en la cabecera (R=..%  C=..%)." },
                        { label: "F7 Q SRAM/Recal", subTab: 6, supportsTime: true,  supportsGroup: true,  defaultGroup: "1-8",
                          desc: "F7 · Q SRAM y Recalibraciones\n\nCarga almacenada en la SRAM del BMS y eventos de recalibración (ajuste V_celda ↔ Vt estimada).\n\nContiene 2 gráficas:\n  • Q SRAM (C) por celda — con marcadores en eventos de recalibración\n  • Recalibración — V_celda vs Vt_estim (mV) como scatter\n\nIdeal para detectar ajustes automáticos del modelo del filtro." }
                    ]

                    // Data stores per sub-tab
                    property var sohPerCell: null
                    property var sohBattery: null
                    property var impedance: null
                    property var eocEod: null
                    property var socData: null
                    property var qData: null
                    property var balHist: null
                    property var recalData: null

                    onVisibleChanged: {
                        if (visible && bmsContainer.dbReady) {
                            applyFamilyPreset()
                            sohBattery = bmsManager.querySohBattery()
                            loadSubTab()
                        }
                    }
                    onFamilyIndexChanged: {
                        applyFamilyPreset()
                    }
                    onSubTabChanged: { if (visible && bmsContainer.dbReady) loadSubTab() }
                    onGroupChanged: { if (visible && bmsContainer.dbReady) loadSubTab() }

                    function activeFamilyMeta() {
                        var i = Math.max(0, Math.min(familyMeta.length - 1, familyIndex))
                        return familyMeta[i]
                    }

                    function applyFamilyPreset() {
                        var m = activeFamilyMeta()
                        subTab = Number(m.subTab)
                        if (m.supportsTime === false) useTime = true
                        if (m.supportsGroup && m.defaultGroup) group = m.defaultGroup
                    }

                    function loadSubTab() {
                        if (subTab === 0) {
                            sohPerCell = bmsManager.querySohPerCell(group, JSON.stringify(bmsContainer.selectedPeriods))
                            sohBattery = bmsManager.querySohBattery()
                        }
                        else if (subTab === 1) impedance = bmsManager.queryRR0ByCell(group, JSON.stringify(bmsContainer.selectedPeriods))
                        else if (subTab === 2) eocEod = bmsManager.queryEocEodSeries(group, JSON.stringify(bmsContainer.selectedPeriods))
                        else if (subTab === 3) {
                            socData = bmsManager.querySocEocEodSeries(group, JSON.stringify(bmsContainer.selectedPeriods))
                            qData   = bmsManager.queryQPerCell(group, JSON.stringify(bmsContainer.selectedPeriods))
                        }
                        else if (subTab === 4) balHist = bmsManager.queryBalancingHistogram()
                        else if (subTab === 5) sohBattery = bmsManager.querySohBattery()
                        else if (subTab === 6) {
                            qData    = bmsManager.queryQPerCell(group, JSON.stringify(bmsContainer.selectedPeriods))
                            recalData = bmsManager.queryRecalibration(group, JSON.stringify(bmsContainer.selectedPeriods))
                        }
                    }

                    function groupBounds() {
                        var p = (group || "1-8").split("-")
                        var lo = Number(p[0])
                        var hi = Number(p[1])
                        if (isNaN(lo) || isNaN(hi)) return { lo: 1, hi: 8 }
                        if (lo > hi) {
                            var t = lo
                            lo = hi
                            hi = t
                        }
                        lo = Math.max(1, Math.min(24, lo))
                        hi = Math.max(1, Math.min(24, hi))
                        return { lo: lo, hi: hi }
                    }

                    function sumRange(arr, lo, hi) {
                        if (!arr || arr.length === 0) return 0
                        var sum = 0
                        for (var i = lo - 1; i <= hi - 1; i++) {
                            sum += Number(arr[i] || 0)
                        }
                        return sum
                    }

                    function balanceTotalsForGroup() {
                        var d = balHist
                        if (!d || d.error) {
                            return { c2cInj: 0, c2cSink: 0, p2cInj: 0 }
                        }
                        var b = groupBounds()
                        return {
                            c2cInj: sumRange(d.c2c_inj || [], b.lo, b.hi),
                            c2cSink: sumRange(d.c2c_sink || [], b.lo, b.hi),
                            p2cInj: sumRange(d.p2c_inj || [], b.lo, b.hi),
                        }
                    }

                    function balanceTotalsGlobal() {
                        var d = balHist
                        if (!d || d.error) {
                            return { c2cInj: 0, c2cSink: 0, p2cInj: 0 }
                        }
                        return {
                            c2cInj: sumRange(d.c2c_inj || [], 1, 24),
                            c2cSink: sumRange(d.c2c_sink || [], 1, 24),
                            p2cInj: sumRange(d.p2c_inj || [], 1, 24),
                        }
                    }

                    function familyTables() {
                        switch (familyIndex) {
                        case 0: return ["soh", "cell_params"]
                        case 1: return ["cell_params"]
                        case 2: return ["soh"]
                        case 3: return ["soh", "q_sram"]
                        case 4: return ["balance_c2c", "balance_p2c"]
                        case 5: return ["cell_params"]
                        case 6: return ["soh", "q_sram", "recalibration"]
                        default: return []
                        }
                    }

                    // ── shared JS helpers embedded as functions ──
                    // (called from Canvas onPaint)
                    function drawGrid(ctx, pad, w, h, yMin, yMax, yUnit) {
                        var ph = h - pad.t - pad.b
                        var pw = w - pad.l - pad.r
                        var steps = 5
                        ctx.strokeStyle = "#334155" + "80"
                        ctx.lineWidth = 0.5
                        for (var i = 0; i <= steps; i++) {
                            var gv = yMin + (yMax - yMin) * i / steps
                            var gy = pad.t + ph * (1 - i / steps)
                            ctx.beginPath(); ctx.moveTo(pad.l, gy); ctx.lineTo(pad.l + pw, gy); ctx.stroke()
                            ctx.fillStyle = "#94a3b8"
                            ctx.font = "9px sans-serif"
                            ctx.textAlign = "right"
                            ctx.fillText(gv.toFixed(1) + yUnit, pad.l - 3, gy + 3)
                        }
                        ctx.textAlign = "start"
                    }

                    function drawScatterSeries(ctx, pad, w, h, series, seriesColors, useIdx, yMin, yMax) {
                        var ph = h - pad.t - pad.b
                        var pw = w - pad.l - pad.r
                        var yRange = yMax - yMin || 1
                        // find x range
                        var xMin = Infinity
                        var xMax = -Infinity
                        for (var s = 0; s < series.length; s++) {
                            var d0 = series[s].y || []
                            for (var j = 0; j < d0.length; j++) {
                                var xv0 = bmsAnalysisContainer.pointXValue(series[s], j, useIdx)
                                if (!isNaN(xv0)) {
                                    xMin = Math.min(xMin, xv0)
                                    xMax = Math.max(xMax, xv0)
                                }
                            }
                        }
                        if (xMin === Infinity || xMax === -Infinity || xMax <= xMin) {
                            xMin = 0; xMax = 1
                        }
                        for (s = 0; s < series.length; s++) {
                            var d = series[s].y
                            if (!d || d.length === 0) continue
                            ctx.fillStyle = seriesColors[s % seriesColors.length]
                            for (var i = 0; i < d.length; i++) {
                                var val = parseFloat(d[i])
                                if (isNaN(val)) continue
                                var xv = bmsAnalysisContainer.pointXValue(series[s], i, useIdx)
                                var px = pad.l + ((xv - xMin) / (xMax - xMin)) * pw
                                var py = pad.t + ph * (1 - (val - yMin) / yRange)
                                ctx.beginPath(); ctx.arc(px, py, 2.5, 0, Math.PI * 2); ctx.fill()
                            }
                        }
                    }

                    function drawTrendLine(ctx, pad, w, h, xs, ys, color, yMin, yMax) {
                        if (!xs || xs.length < 2) return
                        var ph = h - pad.t - pad.b
                        var pw = w - pad.l - pad.r
                        var yRange = yMax - yMin || 1
                        // Least squares
                        var n = 0, sx = 0, sy = 0, sxx = 0, sxy = 0
                        for (var i = 0; i < xs.length; i++) {
                            var xv = xs[i], yv = parseFloat(ys[i])
                            if (isNaN(yv)) continue
                            sx += xv; sy += yv; sxx += xv*xv; sxy += xv*yv; n++
                        }
                        if (n < 2) return
                        var den = n * sxx - sx * sx
                        if (Math.abs(den) < 1e-10) return
                        var m = (n * sxy - sx * sy) / den
                        var b = (sy - m * sx) / n
                        var xMin = Infinity, xMax = -Infinity
                        for (i = 0; i < xs.length; i++) {
                            xMin = Math.min(xMin, xs[i])
                            xMax = Math.max(xMax, xs[i])
                        }
                        if (xMin === Infinity || xMax <= xMin) return
                        var y0 = m * xMin + b
                        var y1 = m * xMax + b
                        ctx.strokeStyle = color; ctx.lineWidth = 2
                        ctx.beginPath()
                        ctx.moveTo(pad.l,
                                   pad.t + ph * (1 - (y0 - yMin) / yRange))
                        ctx.lineTo(pad.l + pw,
                                   pad.t + ph * (1 - (y1 - yMin) / yRange))
                        ctx.stroke()
                    }

                    function parseTsMs(ts) {
                        if (!ts) return NaN
                        var ms = Date.parse(ts)
                        if (isNaN(ms)) ms = Date.parse(String(ts).replace(" ", "T"))
                        return ms
                    }

                    function pointXValue(series, i, useIdx) {
                        if (useIdx) {
                            if (series && series.idx && series.idx.length > i) {
                                var idxVal = Number(series.idx[i])
                                return isNaN(idxVal) ? i : idxVal
                            }
                            return i
                        }
                        if (series && series.ts && series.ts.length > i) {
                            var ms = parseTsMs(series.ts[i])
                            if (!isNaN(ms)) return ms
                        }
                        if (series && series.x && series.x.length > i) {
                            var xval = series.x[i]
                            if (typeof xval === "number") return xval
                            ms = parseTsMs(xval)
                            if (!isNaN(ms)) return ms
                        }
                        return i
                    }

                    // Returns the X array for a pyqtgraph BMS chart according to useTime:
                    //   useTime=false → sequential index 0..N-1 (concatenated)
                    //   useTime=true  → Unix seconds decoded from src.ts[] strings
                    //                    (pyqtgraph DateAxisItem will format them)
                    function xArray(src) {
                        var yvals = (src && src.y) || []
                        var arr = []
                        if (bmsAnalysisContainer.useTime && src && src.ts && src.ts.length === yvals.length) {
                            for (var i = 0; i < yvals.length; i++) {
                                var ms = parseTsMs(src.ts[i])
                                arr.push(isNaN(ms) ? i : ms / 1000.0)
                            }
                        } else {
                            for (var j = 0; j < yvals.length; j++) arr.push(j)
                        }
                        return arr
                    }

                    function drawLegend(ctx, pad, series, seriesColors) {
                        var lx = pad.l, ly = 3
                        for (var s = 0; s < series.length; s++) {
                            ctx.fillStyle = seriesColors[s % seriesColors.length]
                            ctx.beginPath(); ctx.arc(lx + s * 56 + 5, ly + 5, 4, 0, Math.PI * 2); ctx.fill()
                            ctx.fillStyle = "#e2e8f0"
                            ctx.font = "9px sans-serif"
                            ctx.fillText(series[s].name, lx + s * 56 + 12, ly + 9)
                        }
                    }

                    // ── Layout ──
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8

                        // ── Header + sub-tab bar ──
                        Row {
                            spacing: 8
                            Layout.fillWidth: true

                            Text {
                                text: "📊 Análisis COM15"
                                color: colors.text || "#e2e8f0"
                                font.pixelSize: 16; font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Active franjas badge (synced with dashboard checkboxes)
                            Rectangle {
                                visible: (bmsContainer.selectedPeriods || []).length >= 0
                                anchors.verticalCenter: parent.verticalCenter
                                height: 28; radius: 14
                                width: franjaBadgeText.implicitWidth + 26
                                color: (bmsContainer.selectedPeriods || []).length > 0
                                       ? (colors.accent || "#06b6d4") + "22"
                                       : "#f59e0b22"
                                border.color: (bmsContainer.selectedPeriods || []).length > 0
                                       ? (colors.accent || "#06b6d4")
                                       : "#f59e0b"
                                border.width: 1

                                ToolTip.visible: franjaBadgeHover.hovered
                                ToolTip.delay: 300
                                ToolTip.text: (bmsContainer.selectedPeriods || []).length > 0
                                    ? "Las gráficas se filtran por estas franjas. Cambia la selección en el tab BMS Dashboard."
                                    : "Sin franjas seleccionadas: las gráficas se vacían. Marca al menos un log en el Dashboard."
                                HoverHandler { id: franjaBadgeHover }

                                Row {
                                    anchors.centerIn: parent; spacing: 6
                                    Image {
                                        source: iconSource("fa5s.layer-group",
                                            (bmsContainer.selectedPeriods || []).length > 0
                                                ? (colors.accent || "#06b6d4") : "#f59e0b", 11)
                                        sourceSize: Qt.size(11, 11); smooth: true
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        id: franjaBadgeText
                                        text: (bmsContainer.selectedPeriods || []).length
                                              + " franja" + (((bmsContainer.selectedPeriods || []).length === 1) ? "" : "s")
                                              + " activa" + (((bmsContainer.selectedPeriods || []).length === 1) ? "" : "s")
                                        color: (bmsContainer.selectedPeriods || []).length > 0
                                            ? (colors.accent || "#06b6d4") : "#f59e0b"
                                        font.pixelSize: 11; font.bold: true
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: panel.bmsCurrentTab = 1   // jump back to dashboard
                                }
                            }

                            // Mode toggle Time/Cycles
                            Rectangle {
                                width: 130; height: 28; radius: 6
                                visible: bmsAnalysisContainer.activeFamilyMeta().supportsTime
                                color: colors.surface || "#282840"
                                border.color: colors.border || "#334155"
                                anchors.verticalCenter: parent.verticalCenter

                                ToolTip.visible: modeHover.hovered
                                ToolTip.delay: 400
                                ToolTip.timeout: 10000
                                ToolTip.text: "Eje X de las gráficas:\n\n• Tiempo — ticks reales (hh:mm, día) según el timestamp de cada muestra. Se respetan los huecos entre logs/franjas seleccionados en el dashboard.\n\n• Compactado — índice secuencial 0..N-1 concatenando las muestras de los logs/franjas activos sin huecos (cómodo para comparar dispersiones y nº de eventos)."
                                HoverHandler { id: modeHover }
                                Row {
                                    anchors.fill: parent

                                    Rectangle {
                                        width: parent.width / 2; height: parent.height
                                        radius: 6
                                        color: bmsAnalysisContainer.useTime
                                            ? (colors.accent || "#06b6d4") + "40" : "transparent"
                                        Text {
                                            anchors.centerIn: parent; text: "Tiempo"
                                            color: bmsAnalysisContainer.useTime
                                                ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
                                            font.pixelSize: 11
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: bmsAnalysisContainer.useTime = true
                                        }
                                    }
                                    Rectangle {
                                        width: parent.width / 2; height: parent.height
                                        radius: 6
                                        color: !bmsAnalysisContainer.useTime
                                            ? (colors.accent || "#06b6d4") + "40" : "transparent"
                                        Text {
                                            anchors.centerIn: parent; text: "Compactado"
                                            color: !bmsAnalysisContainer.useTime
                                                ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
                                            font.pixelSize: 11
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: bmsAnalysisContainer.useTime = false
                                        }
                                    }
                                }
                            }

                            // Group selector
                            Row {
                                spacing: 8
                                visible: bmsAnalysisContainer.activeFamilyMeta().supportsGroup

                                Repeater {
                                    model: ["1-8", "9-16", "17-24"]
                                    Rectangle {
                                        required property string modelData
                                        width: 56; height: 28; radius: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: bmsAnalysisContainer.group === modelData
                                            ? (colors.accent || "#06b6d4") + "40" : "transparent"
                                        border.color: bmsAnalysisContainer.group === modelData
                                            ? (colors.accent || "#06b6d4") : (colors.border || "#334155")
                                        Text {
                                            anchors.centerIn: parent; text: modelData; font.pixelSize: 11
                                            color: bmsAnalysisContainer.group === modelData
                                                ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
                                        }
                                        ToolTip.visible: grpHover.hovered
                                        ToolTip.delay: 400
                                        ToolTip.timeout: 8000
                                        ToolTip.text: "Grupo de celdas " + modelData + "\n\nLa batería tiene 24 celdas divididas en 3 grupos de 8. Las gráficas con una línea por celda solo muestran el grupo seleccionado para no saturar la vista."
                                        HoverHandler { id: grpHover }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: bmsAnalysisContainer.group = modelData
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: (bmsAnalysisContainer.familyIndex === 0 || bmsAnalysisContainer.familyIndex === 5) &&
                                         bmsAnalysisContainer.sohBattery &&
                                         bmsAnalysisContainer.sohBattery.series &&
                                         bmsAnalysisContainer.sohBattery.series.length >= 2 &&
                                         bmsAnalysisContainer.sohBattery.series[0].y &&
                                         bmsAnalysisContainer.sohBattery.series[0].y.length > 0
                                text: {
                                    var bat = bmsAnalysisContainer.sohBattery
                                    if (!bat || !bat.series || bat.series.length < 2) return ""
                                    var s = bat.series
                                    if (!s[0].y || s[0].y.length === 0) return ""
                                    var i = s[0].y.length - 1
                                    var r = s[0].y[i]
                                    var c = s[1] && s[1].y && s[1].y.length > 0 ? s[1].y[Math.min(i, s[1].y.length-1)] : 0
                                    return "SOH batería: R=" + Number(r).toFixed(2) + "%  C=" + Number(c).toFixed(2) + "%"
                                }
                                color: colors.textSecondary || "#94a3b8"
                                font.pixelSize: 11
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // No-data warning
                            Text {
                                visible: !bmsContainer.dbReady
                                text: "⚠ Procesa el log primero (pestaña Dashboard)"
                                color: "#f97316"; font.pixelSize: 12
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        // ── Families bar ──
                        Row {
                            spacing: 4
                            Repeater {
                                model: bmsAnalysisContainer.familyMeta
                                Rectangle {
                                    required property var modelData
                                    required property int index
                                    width: Math.max(stLbl.implicitWidth + 20, 80); height: 28; radius: 6
                                    color: bmsAnalysisContainer.familyIndex === index
                                        ? (colors.accent || "#06b6d4") + "30" : "transparent"
                                    border.color: bmsAnalysisContainer.familyIndex === index
                                        ? (colors.accent || "#06b6d4") : (colors.border || "#334155")
                                    Text {
                                        id: stLbl; anchors.centerIn: parent; text: modelData.label
                                        font.pixelSize: 12
                                        color: bmsAnalysisContainer.familyIndex === index
                                            ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
                                        font.bold: bmsAnalysisContainer.familyIndex === index
                                    }
                                    ToolTip.visible: famHover.hovered && !!modelData.desc
                                    ToolTip.delay: 400
                                    ToolTip.timeout: 12000
                                    ToolTip.text: modelData.desc || modelData.label
                                    HoverHandler { id: famHover }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: bmsAnalysisContainer.familyIndex = index
                                    }
                                }
                            }
                        }

                        // ─────────────────────────────────────────────
                        //  SUB-TAB 0: SOH R y SOH C por celda
                        // ─────────────────────────────────────────────
                        StackLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            currentIndex: bmsAnalysisContainer.subTab

                            // ── SUB 0: SOH R / SOH C por celda (scatter + trend) ──
                            Flickable {
                                clip: true; contentHeight: sohAnalCol.height
                                boundsBehavior: Flickable.StopAtBounds
                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; active: true }

                                ColumnLayout {
                                    id: sohAnalCol; width: parent.width; spacing: 10

                                    Repeater {
                                        model: [
                                            { title: "SOH R (%) por celda — Celdas " + bmsAnalysisContainer.group,
                                              key: "sohr", yUnit: "%" },
                                            { title: "SOH C (%) por celda — Celdas " + bmsAnalysisContainer.group,
                                              key: "sohc", yUnit: "%" }
                                        ]

                                        Rectangle {
                                            required property var modelData
                                            required property int index
                                            Layout.fillWidth: true; height: 540; radius: 8
                                            color: (colors.surface || "#282840") + "80"
                                            border.color: colors.border || "#334155"

                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 10; spacing: 4

                                                Text {
                                                    text: modelData.title
                                                    color: colors.accent || "#06b6d4"
                                                    font.pixelSize: 13; font.bold: true
                                                }

                                                Text {
                                                    visible: {
                                                        var d = bmsAnalysisContainer.sohPerCell
                                                        return !d || (d.series_sohr && d.series_sohr.length === 0)
                                                    }
                                                    text: "Sin datos — procesa el log primero"
                                                    color: colors.textSecondary || "#94a3b8"
                                                    font.pixelSize: 12
                                                    Layout.alignment: Qt.AlignHCenter
                                                }

                                                Components.BmsPyqtgraphChart {
                                                    id: sohCellChart
                                                    Layout.fillWidth: true; Layout.fillHeight: true
                                                    property int chartIdx: index
                                                    visible: {
                                                        var d = bmsAnalysisContainer.sohPerCell
                                                        if (!d || d.error) return false
                                                        var s = chartIdx === 0 ? d.series_sohr : d.series_sohc
                                                        return s && s.length > 0
                                                    }
                                                    chartKey: "bms_f1_" + (index === 0 ? "sohr" : "sohc") + "_" + bmsAnalysisContainer.group
                                                    title: modelData.title
                                                    analysisPeriods: bmsContainer.selectedPeriods
                                                    yLabel: "%"
                                                    showTimeAxis: bmsAnalysisContainer.useTime
                                                    gapThreshold: bmsAnalysisContainer.timeGapThreshold
                                                    drawMode: "both"
                                                    colors: root.colors
                                                    series: {
                                                        var d = bmsAnalysisContainer.sohPerCell
                                                        if (!d || d.error) return []
                                                        var s = chartIdx === 0 ? d.series_sohr : d.series_sohc
                                                        if (!s) return []
                                                        var normalized = []
                                                        for (var i = 0; i < s.length; i++) {
                                                            var src = s[i]
                                                            var yvals = src.y || []
                                                            var xvals = bmsAnalysisContainer.xArray(src)
                                                            normalized.push({
                                                                name: src.name || ("Cell " + (i + 1)),
                                                                x: xvals,
                                                                y: yvals
                                                            })
                                                        }
                                                        return normalized
                                                    }
                                                    Connections {
                                                        target: bmsAnalysisContainer
                                                        function onSohPerCellChanged() { sohCellChart.reload() }
                                                        function onUseTimeChanged() { sohCellChart.reload() }
                                                        function onGroupChanged() { sohCellChart.reload() }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ── SUB 1: Impedancia por familia (R0, R, R+R0) ──
                            Flickable {
                                clip: true; contentHeight: impCol.height
                                boundsBehavior: Flickable.StopAtBounds
                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; active: true }

                                ColumnLayout {
                                    id: impCol; width: parent.width; spacing: 10

                                    Repeater {
                                        model: [
                                            { title: "R0 filtrada (mΩ)", key: "series_r0" },
                                            { title: "R filtrada (mΩ)", key: "series_r" },
                                            { title: "R + R0 filtrada (mΩ)", key: "series_rr0" }
                                        ]

                                        Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true; height: 540; radius: 8
                                            color: (colors.surface || "#282840") + "80"
                                            border.color: colors.border || "#334155"

                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 10; spacing: 4

                                                Text {
                                                    text: modelData.title + " — Celdas " + bmsAnalysisContainer.group
                                                    color: colors.accent || "#06b6d4"
                                                    font.pixelSize: 13; font.bold: true
                                                }

                                                Text {
                                                    visible: {
                                                        var d = bmsAnalysisContainer.impedance
                                                        if (!d) return true
                                                        var s = d[modelData.key]
                                                        return !s || s.length === 0
                                                    }
                                                    text: "Sin datos de impedancia"
                                                    color: colors.textSecondary || "#94a3b8"; font.pixelSize: 12
                                                    Layout.alignment: Qt.AlignHCenter
                                                }

                                                Components.BmsPyqtgraphChart {
                                                    id: impInteractiveChart
                                                    Layout.fillWidth: true
                                                    Layout.fillHeight: true
                                                    visible: {
                                                        var d = bmsAnalysisContainer.impedance
                                                        if (!d) return false
                                                        var s = d[modelData.key]
                                                        return s && s.length > 0
                                                    }
                                                    chartKey: "bms_f2_" + modelData.key + "_" + bmsAnalysisContainer.group
                                                    title: modelData.title + " — Celdas " + bmsAnalysisContainer.group
                                                    analysisPeriods: bmsContainer.selectedPeriods
                                                    yLabel: "mOhm"
                                                    showTimeAxis: bmsAnalysisContainer.useTime
                                                    gapThreshold: bmsAnalysisContainer.timeGapThreshold
                                                    drawMode: "both"
                                                    colors: root.colors
                                                    series: {
                                                        var d = bmsAnalysisContainer.impedance
                                                        if (!d) return []
                                                        var s = d[modelData.key]
                                                        if (!s) return []
                                                        var normalized = []
                                                        for (var i = 0; i < s.length; i++) {
                                                            var src = s[i]
                                                            var yvals = src.y || []
                                                            var xvals = bmsAnalysisContainer.xArray(src)
                                                            normalized.push({
                                                                name: src.name || ("Serie " + (i + 1)),
                                                                x: xvals,
                                                                y: yvals
                                                            })
                                                        }
                                                        return normalized
                                                    }
                                                    Connections {
                                                        target: bmsAnalysisContainer
                                                        function onImpedanceChanged() { impInteractiveChart.reload() }
                                                        function onUseTimeChanged() { impInteractiveChart.reload() }
                                                        function onGroupChanged() { impInteractiveChart.reload() }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ── SUB 2: EOC / EOD ──
                            Flickable {
                                clip: true; contentHeight: eocCol.height
                                boundsBehavior: Flickable.StopAtBounds
                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; active: true }

                                ColumnLayout {
                                    id: eocCol; width: parent.width; spacing: 10

                                    Repeater {
                                        model: [
                                            { title: "EOC / EOD — Tensión celda (mV)", showV: true },
                                            { title: "EOC / EOD — SOC (%)", showV: false }
                                        ]

                                        Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true; height: 540; radius: 8
                                            color: (colors.surface || "#282840") + "80"
                                            border.color: colors.border || "#334155"

                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 10; spacing: 4

                                                Text {
                                                    text: modelData.title + " — Celdas " + bmsAnalysisContainer.group
                                                    color: colors.accent || "#06b6d4"
                                                    font.pixelSize: 13; font.bold: true
                                                }

                                                Text {
                                                    visible: !bmsAnalysisContainer.eocEod ||
                                                             (bmsAnalysisContainer.eocEod.eoc &&
                                                              bmsAnalysisContainer.eocEod.eoc.length === 0)
                                                    text: "Sin eventos EOC/EOD detectados"
                                                    color: colors.textSecondary || "#94a3b8"; font.pixelSize: 12
                                                    Layout.alignment: Qt.AlignHCenter
                                                }

                                                Components.BmsPyqtgraphChart {
                                                    id: eocCellChart
                                                    Layout.fillWidth: true; Layout.fillHeight: true
                                                    property bool showVolt: modelData.showV
                                                    visible: {
                                                        var d = bmsAnalysisContainer.eocEod
                                                        if (!d) return false
                                                        var s = showVolt ? (d.series_voltage || []) : (d.series_soc || [])
                                                        return s.length > 0
                                                    }
                                                    chartKey: "bms_f3_" + (showVolt ? "volt" : "soc") + "_" + bmsAnalysisContainer.group
                                                    title: modelData.title
                                                    analysisPeriods: bmsContainer.selectedPeriods
                                                    yLabel: showVolt ? "mV" : "%"
                                                    showTimeAxis: bmsAnalysisContainer.useTime
                                                    gapThreshold: bmsAnalysisContainer.timeGapThreshold
                                                    drawMode: "both"
                                                    colors: root.colors
                                                    series: {
                                                        var d = bmsAnalysisContainer.eocEod
                                                        if (!d) return []
                                                        var s = showVolt ? (d.series_voltage || []) : (d.series_soc || [])
                                                        var out = []
                                                        for (var i = 0; i < s.length; i++) {
                                                            var src = s[i]
                                                            var yvals = src.y || []
                                                            var xvals = bmsAnalysisContainer.xArray(src)
                                                            out.push({
                                                                name: src.name || (i === 0 ? "EOC" : "EOD"),
                                                                x: xvals,
                                                                y: yvals
                                                            })
                                                        }
                                                        return out
                                                    }
                                                    Connections {
                                                        target: bmsAnalysisContainer
                                                        function onEocEodChanged() { eocCellChart.reload() }
                                                        function onUseTimeChanged() { eocCellChart.reload() }
                                                        function onGroupChanged() { eocCellChart.reload() }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ── SUB 3: SOC / Q ──
                            Flickable {
                                clip: true; contentHeight: socQCol.height
                                boundsBehavior: Flickable.StopAtBounds
                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; active: true }

                                ColumnLayout {
                                    id: socQCol; width: parent.width; spacing: 10

                                    // SOC inicial / final
                                    Rectangle {
                                        Layout.fillWidth: true; height: 540; radius: 8
                                        color: (colors.surface || "#282840") + "80"
                                        border.color: colors.border || "#334155"

                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 4

                                            Text {
                                                text: "SOC Inicial / Final (%) — Celdas " + bmsAnalysisContainer.group
                                                color: colors.accent || "#06b6d4"
                                                font.pixelSize: 13; font.bold: true
                                            }

                                            Components.BmsPyqtgraphChart {
                                                id: socAnaChart
                                                Layout.fillWidth: true; Layout.fillHeight: true
                                                visible: {
                                                    var d = bmsAnalysisContainer.socData
                                                    return d && d.series_init && d.series_init.length > 0
                                                }
                                                chartKey: "bms_f4_soc_" + bmsAnalysisContainer.group
                                                title: "SOC Inicial / Final"
                                                analysisPeriods: bmsContainer.selectedPeriods
                                                yLabel: "%"
                                                showTimeAxis: bmsAnalysisContainer.useTime
                                                gapThreshold: bmsAnalysisContainer.timeGapThreshold
                                                drawMode: "both"
                                                colors: root.colors
                                                series: {
                                                    var d = bmsAnalysisContainer.socData
                                                    if (!d || !d.series_init) return []
                                                    var out = []
                                                    var init = d.series_init || []
                                                    var fin = d.series_final || []
                                                    for (var i = 0; i < init.length; i++) {
                                                        var src = init[i]
                                                        var yvals = src.y || []
                                                        var xvals = bmsAnalysisContainer.xArray(src)
                                                        out.push({ name: (src.name || ("C" + (i+1))) + " ini", x: xvals, y: yvals })
                                                    }
                                                    for (i = 0; i < fin.length; i++) {
                                                        src = fin[i]
                                                        yvals = src.y || []
                                                        xvals = bmsAnalysisContainer.xArray(src)
                                                        out.push({ name: (src.name || ("C" + (i+1))) + " fin", x: xvals, y: yvals })
                                                    }
                                                    return out
                                                }
                                                Connections {
                                                    target: bmsAnalysisContainer
                                                    function onSocDataChanged() { socAnaChart.reload() }
                                                    function onUseTimeChanged() { socAnaChart.reload() }
                                                    function onGroupChanged() { socAnaChart.reload() }
                                                }
                                            }
                                        }
                                    }

                                    // Q filtrada por celda
                                    Rectangle {
                                        Layout.fillWidth: true; height: 520; radius: 8
                                        color: (colors.surface || "#282840") + "80"
                                        border.color: colors.border || "#334155"

                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 4

                                            Text {
                                                text: "Q filtrada (C) por celda — Celdas " + bmsAnalysisContainer.group
                                                color: colors.accent || "#06b6d4"
                                                font.pixelSize: 13; font.bold: true
                                            }

                                            Components.BmsPyqtgraphChart {
                                                id: qAnaChart
                                                Layout.fillWidth: true; Layout.fillHeight: true
                                                visible: {
                                                    var d = bmsAnalysisContainer.qData
                                                    return d && d.series_q && d.series_q.length > 0
                                                }
                                                chartKey: "bms_f4_q_" + bmsAnalysisContainer.group
                                                title: "Q filtrada (C) por celda"
                                                analysisPeriods: bmsContainer.selectedPeriods
                                                yLabel: "C"
                                                showTimeAxis: bmsAnalysisContainer.useTime
                                                gapThreshold: bmsAnalysisContainer.timeGapThreshold
                                                drawMode: "both"
                                                colors: root.colors
                                                series: {
                                                    var d = bmsAnalysisContainer.qData
                                                    if (!d || !d.series_q) return []
                                                    var out = []
                                                    for (var i = 0; i < d.series_q.length; i++) {
                                                        var src = d.series_q[i]
                                                        var yvals = src.y || []
                                                        var xvals = bmsAnalysisContainer.xArray(src)
                                                        out.push({
                                                            name: src.name || ("Cell " + (i + 1)),
                                                            x: xvals,
                                                            y: yvals
                                                        })
                                                    }
                                                    return out
                                                }
                                                Connections {
                                                    target: bmsAnalysisContainer
                                                    function onQDataChanged() { qAnaChart.reload() }
                                                    function onUseTimeChanged() { qAnaChart.reload() }
                                                    function onGroupChanged() { qAnaChart.reload() }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ── SUB 4: Balanceo ──
                            Flickable {
                                clip: true; contentHeight: balCol.height
                                boundsBehavior: Flickable.StopAtBounds
                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; active: true }

                                ColumnLayout {
                                    id: balCol; width: parent.width; spacing: 10

                                    // C2C bar
                                    Rectangle {
                                        Layout.fillWidth: true; height: 520; radius: 8
                                        color: (colors.surface || "#282840") + "80"
                                        border.color: colors.border || "#334155"

                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 4

                                            Text {
                                                text: "C2C — Inyectado e Inyectable por Celda"
                                                color: colors.accent || "#06b6d4"
                                                font.pixelSize: 13; font.bold: true
                                            }

                                            Components.BmsPyqtgraphChart {
                                                id: c2cBarChart
                                                Layout.fillWidth: true; Layout.fillHeight: true
                                                visible: {
                                                    var d = bmsAnalysisContainer.balHist
                                                    return d && !d.error
                                                }
                                                chartKey: "bms_f5_c2c_" + bmsAnalysisContainer.group
                                                title: "C2C — Inyectado / Sinked por celda"
                                                yLabel: "Eventos"
                                                showTimeAxis: false
                                                graphType: "bar"
                                                colors: root.colors
                                                series: {
                                                    var d = bmsAnalysisContainer.balHist
                                                    if (!d || d.error) return []
                                                    var xs = []
                                                    for (var i = 0; i < 24; i++) xs.push(i + 1)
                                                    var inj = [], sink = []
                                                    for (i = 0; i < 24; i++) {
                                                        inj.push((d.c2c_inj && d.c2c_inj[i]) || 0)
                                                        sink.push((d.c2c_sink && d.c2c_sink[i]) || 0)
                                                    }
                                                    return [
                                                        { name: "Inyectado", x: xs, y: inj },
                                                        { name: "Sinked",    x: xs, y: sink }
                                                    ]
                                                }
                                                Connections {
                                                    target: bmsAnalysisContainer
                                                    function onBalHistChanged() { c2cBarChart.reload() }
                                                    function onGroupChanged()   { c2cBarChart.reload() }
                                                }
                                            }
                                        }
                                    }

                                    // P2C bar
                                    Rectangle {
                                        Layout.fillWidth: true; height: 520; radius: 8
                                        color: (colors.surface || "#282840") + "80"
                                        border.color: colors.border || "#334155"

                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 4

                                            Text {
                                                text: "P2C — Inyectado por Celda"
                                                color: colors.accent || "#06b6d4"
                                                font.pixelSize: 13; font.bold: true
                                            }

                                            Components.BmsPyqtgraphChart {
                                                id: p2cBarChart
                                                Layout.fillWidth: true; Layout.fillHeight: true
                                                visible: {
                                                    var d = bmsAnalysisContainer.balHist
                                                    return d && !d.error
                                                }
                                                chartKey: "bms_f5_p2c_" + bmsAnalysisContainer.group
                                                title: "P2C — Inyectado por celda"
                                                yLabel: "Eventos"
                                                showTimeAxis: false
                                                graphType: "bar"
                                                colors: root.colors
                                                series: {
                                                    var d = bmsAnalysisContainer.balHist
                                                    if (!d || d.error) return []
                                                    var xs = []
                                                    for (var i = 0; i < 24; i++) xs.push(i + 1)
                                                    var inj = []
                                                    for (i = 0; i < 24; i++)
                                                        inj.push((d.p2c_inj && d.p2c_inj[i]) || 0)
                                                    return [ { name: "P2C Inyectado", x: xs, y: inj } ]
                                                }
                                                Connections {
                                                    target: bmsAnalysisContainer
                                                    function onBalHistChanged() { p2cBarChart.reload() }
                                                    function onGroupChanged()   { p2cBarChart.reload() }
                                                }
                                            }
                                        }
                                    }

                                    // C2C + P2C totals summary row
                                    Row {
                                        spacing: 20
                                        Text {
                                            text: {
                                                var g = bmsAnalysisContainer.balanceTotalsForGroup()
                                                var t = bmsAnalysisContainer.balanceTotalsGlobal()
                                                return "C2C Inj " + bmsAnalysisContainer.group + ": " + g.c2cInj
                                                    + "  |  Total: " + t.c2cInj
                                            }
                                            color: "#3b82f6"; font.pixelSize: 13; font.bold: true
                                        }
                                        Text {
                                            text: {
                                                var g = bmsAnalysisContainer.balanceTotalsForGroup()
                                                var t = bmsAnalysisContainer.balanceTotalsGlobal()
                                                return "C2C Sink " + bmsAnalysisContainer.group + ": " + g.c2cSink
                                                    + "  |  Total: " + t.c2cSink
                                            }
                                            color: "#ef4444"; font.pixelSize: 13; font.bold: true
                                        }
                                        Text {
                                            text: {
                                                var g = bmsAnalysisContainer.balanceTotalsForGroup()
                                                var t = bmsAnalysisContainer.balanceTotalsGlobal()
                                                return "P2C Inj " + bmsAnalysisContainer.group + ": " + g.p2cInj
                                                    + "  |  Total: " + t.p2cInj
                                            }
                                            color: "#22c55e"; font.pixelSize: 13; font.bold: true
                                        }
                                    }
                                }
                            }

                            // ── SUB 5: SOH Batería (dual-línea SOH_R + SOH_C) ──
                            Flickable {
                                clip: true; contentHeight: sohBatCol.height
                                boundsBehavior: Flickable.StopAtBounds
                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; active: true }

                                ColumnLayout {
                                    id: sohBatCol; width: parent.width; spacing: 10

                                    Rectangle {
                                        Layout.fillWidth: true; height: 560; radius: 8
                                        color: (colors.surface || "#282840") + "80"
                                        border.color: colors.border || "#334155"

                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 4

                                            Text {
                                                text: "SOH Batería — SOH_R (%) y SOH_C (%)"
                                                color: colors.accent || "#06b6d4"
                                                font.pixelSize: 13; font.bold: true
                                            }

                                            Text {
                                                visible: {
                                                    var d = bmsAnalysisContainer.sohBattery
                                                    return !d || !d.series || d.series.length < 2 ||
                                                           !d.series[0].y || d.series[0].y.length === 0
                                                }
                                                text: "Sin datos SOH batería — procesa el log primero"
                                                color: colors.textSecondary || "#94a3b8"; font.pixelSize: 12
                                                Layout.alignment: Qt.AlignHCenter
                                            }

                                            Components.BmsPyqtgraphChart {
                                                id: sohBatChart
                                                Layout.fillWidth: true; Layout.fillHeight: true
                                                visible: {
                                                    var d = bmsAnalysisContainer.sohBattery
                                                    return d && d.series && d.series.length >= 2 &&
                                                           d.series[0].y && d.series[0].y.length > 0
                                                }
                                                chartKey: "bms_f6_sohbat"
                                                title: "SOH batería"
                                                yLabel: "%"
                                                showTimeAxis: bmsAnalysisContainer.useTime
                                                gapThreshold: bmsAnalysisContainer.timeGapThreshold
                                                drawMode: "both"
                                                colors: root.colors
                                                series: {
                                                    var d = bmsAnalysisContainer.sohBattery
                                                    if (!d || !d.series || d.series.length < 2) return []
                                                    var out = []
                                                    for (var i = 0; i < d.series.length; i++) {
                                                        var src = d.series[i]
                                                        var yvals = src.y || []
                                                        var xvals = bmsAnalysisContainer.xArray(src)
                                                        out.push({
                                                            name: src.name || ("Serie " + (i + 1)),
                                                            x: xvals,
                                                            y: yvals
                                                        })
                                                    }
                                                    return out
                                                }
                                                Connections {
                                                    target: bmsAnalysisContainer
                                                    function onSohBatteryChanged() { sohBatChart.reload() }
                                                    function onUseTimeChanged() { sohBatChart.reload() }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ── SUB 6: Q SRAM + Recalibración ──
                            Flickable {
                                clip: true; contentHeight: qRecalCol.height
                                boundsBehavior: Flickable.StopAtBounds
                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; active: true }

                                ColumnLayout {
                                    id: qRecalCol; width: parent.width; spacing: 10

                                    // Q SRAM por celda
                                    Rectangle {
                                        Layout.fillWidth: true; height: 540; radius: 8
                                        color: (colors.surface || "#282840") + "80"
                                        border.color: colors.border || "#334155"

                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 4

                                            Text {
                                                text: "Q SRAM (C) por celda — Celdas " + bmsAnalysisContainer.group
                                                color: colors.accent || "#06b6d4"
                                                font.pixelSize: 13; font.bold: true
                                            }

                                            Components.BmsPyqtgraphChart {
                                                id: qRecalChart
                                                Layout.fillWidth: true; Layout.fillHeight: true
                                                visible: {
                                                    var d = bmsAnalysisContainer.qData
                                                    return d && d.series_q && d.series_q.length > 0
                                                }
                                                chartKey: "bms_f7_q_" + bmsAnalysisContainer.group
                                                title: "Q SRAM (C) por celda"
                                                analysisPeriods: bmsContainer.selectedPeriods
                                                yLabel: "C"
                                                showTimeAxis: bmsAnalysisContainer.useTime
                                                gapThreshold: bmsAnalysisContainer.timeGapThreshold
                                                drawMode: "both"
                                                colors: root.colors
                                                markerColor: "#f59e0b"
                                                series: {
                                                    var d = bmsAnalysisContainer.qData
                                                    if (!d || !d.series_q) return []
                                                    var out = []
                                                    for (var i = 0; i < d.series_q.length; i++) {
                                                        var src = d.series_q[i]
                                                        var yvals = src.y || []
                                                        var xvals = bmsAnalysisContainer.xArray(src)
                                                        out.push({
                                                            name: src.name || ("Cell " + (i + 1)),
                                                            x: xvals,
                                                            y: yvals
                                                        })
                                                    }
                                                    return out
                                                }
                                                markers: {
                                                    var rec = bmsAnalysisContainer.recalData
                                                    var d = bmsAnalysisContainer.qData
                                                    if (!rec || !rec.series || rec.series.length === 0) return []
                                                    if (!d || !d.series_q || d.series_q.length === 0) return []
                                                    // Map recal indices to the Q sample axis by nearest-timestamp bucket.
                                                    var qSeries = d.series_q[0]
                                                    var qLen = (qSeries && qSeries.y) ? qSeries.y.length : 0
                                                    if (qLen === 0) return []
                                                    var total = 0
                                                    for (var i = 0; i < rec.series.length; i++)
                                                        total += (rec.series[i].y ? rec.series[i].y.length : 0)
                                                    if (total === 0) return []
                                                    var out = []
                                                    var step = qLen / Math.max(1, total)
                                                    var idx = 0
                                                    for (i = 0; i < rec.series.length; i++) {
                                                        var rs = rec.series[i]
                                                        if (!rs.y) continue
                                                        for (var k = 0; k < rs.y.length; k++) {
                                                            out.push(Math.min(qLen - 1, Math.round(idx * step)))
                                                            idx++
                                                        }
                                                    }
                                                    return out
                                                }
                                                Connections {
                                                    target: bmsAnalysisContainer
                                                    function onQDataChanged()    { qRecalChart.reload() }
                                                    function onRecalDataChanged() { qRecalChart.reload() }
                                                    function onUseTimeChanged()  { qRecalChart.reload() }
                                                    function onGroupChanged()    { qRecalChart.reload() }
                                                }
                                            }
                                        }
                                    }

                                    // Recalibración: v_cell vs vt_estim scatter
                                    Rectangle {
                                        Layout.fillWidth: true; height: 520; radius: 8
                                        color: (colors.surface || "#282840") + "80"
                                        border.color: colors.border || "#334155"

                                        ColumnLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 4

                                            Text {
                                                text: "Recalibración — V celda vs Vt estimada (mV)"
                                                color: colors.accent || "#06b6d4"
                                                font.pixelSize: 13; font.bold: true
                                            }

                                            Text {
                                                visible: {
                                                    var r = bmsAnalysisContainer.recalData
                                                    return !r || !r.series || r.series.length === 0
                                                }
                                                text: "Sin eventos de recalibración en el rango seleccionado"
                                                color: colors.textSecondary || "#94a3b8"; font.pixelSize: 12
                                                Layout.alignment: Qt.AlignHCenter
                                            }

                                            Components.BmsPyqtgraphChart {
                                                id: recalChart
                                                Layout.fillWidth: true; Layout.fillHeight: true
                                                visible: {
                                                    var r = bmsAnalysisContainer.recalData
                                                    return r && r.series && r.series.length > 0
                                                }
                                                chartKey: "bms_f7_recal_" + bmsAnalysisContainer.group
                                                title: "Recalibración — V celda vs Vt estimada"
                                                analysisPeriods: bmsContainer.selectedPeriods
                                                yLabel: "mV"
                                                showTimeAxis: bmsAnalysisContainer.useTime
                                                gapThreshold: bmsAnalysisContainer.timeGapThreshold
                                                drawMode: "both"
                                                colors: root.colors
                                                series: {
                                                    var rec = bmsAnalysisContainer.recalData
                                                    if (!rec || !rec.series) return []
                                                    var out = []
                                                    for (var i = 0; i < rec.series.length; i++) {
                                                        var src = rec.series[i]
                                                        var yvals = src.y || []
                                                        var xvals = bmsAnalysisContainer.xArray(src)
                                                        out.push({
                                                            name: src.name || ("Cell " + (i + 1)),
                                                            x: xvals,
                                                            y: yvals
                                                        })
                                                    }
                                                    return out
                                                }
                                                Connections {
                                                    target: bmsAnalysisContainer
                                                    function onRecalDataChanged() { recalChart.reload() }
                                                    function onUseTimeChanged()   { recalChart.reload() }
                                                    function onGroupChanged()     { recalChart.reload() }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── Export row ──
                        Row {
                            spacing: 8
                            visible: bmsContainer.dbReady

                            Text {
                                text: "Exportar:"
                                color: colors.text || "#e2e8f0"; font.pixelSize: 12
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Rectangle {
                                width: famExpTxt.implicitWidth + 16; height: 24; radius: 5
                                color: famExpMA.containsMouse ? (colors.hover || "#334155") : (colors.surface || "#282840")
                                border.color: colors.border || "#334155"
                                Text {
                                    id: famExpTxt; anchors.centerIn: parent
                                    text: "Exportar familia"
                                    color: colors.text || "#e2e8f0"; font.pixelSize: 10
                                }
                                MouseArea {
                                    id: famExpMA; anchors.fill: parent; hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        var meta = graphManager.getGraphMeta(panel.graphId)
                                        var logDir = meta.log_file.replace(/[^/\\]*$/, "")
                                        var tables = bmsAnalysisContainer.familyTables()
                                        bmsExportTablesFolderDialog.pendingTables = tables
                                        bmsExportTablesFolderDialog.familyLabel = bmsAnalysisContainer.activeFamilyMeta().label
                                        bmsExportTablesFolderDialog.statusCallback = function(m) { anExpStatus.text = m }
                                        bmsExportTablesFolderDialog.currentFolder = "file:///" + logDir
                                        bmsExportTablesFolderDialog.open()
                                    }
                                }
                            }
                            Repeater {
                                model: ["cell_params", "soh", "balance_c2c", "balance_p2c", "recalibration", "q_sram"]
                                Rectangle {
                                    required property string modelData
                                    width: anExpTxt.implicitWidth + 14; height: 24; radius: 5
                                    color: anExpMA.containsMouse ? (colors.hover || "#334155") : (colors.surface || "#282840")
                                    border.color: colors.border || "#334155"
                                    Text {
                                        id: anExpTxt; anchors.centerIn: parent; text: modelData
                                        color: colors.text || "#e2e8f0"; font.pixelSize: 10
                                    }
                                    MouseArea {
                                        id: anExpMA; anchors.fill: parent; hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var meta = graphManager.getGraphMeta(panel.graphId)
                                            var logDir = meta.log_file.replace(/[^/\\]*$/, "")
                                            bmsSaveTableCsvDialog.pendingTable = modelData
                                            bmsSaveTableCsvDialog.statusCallback = function(m) { anExpStatus.text = m }
                                            bmsSaveTableCsvDialog.currentFolder = "file:///" + logDir
                                            bmsSaveTableCsvDialog.selectedFile = "file:///" + logDir + bmsManager.fileStemFor(modelData) + ".csv"
                                            bmsSaveTableCsvDialog.open()
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            id: anExpStatus; text: ""; color: colors.textSecondary || "#94a3b8"
                            font.pixelSize: 11; visible: text !== ""
                        }
                    }
                }

                // ═══════════════════════════════════════
                //  1553 BUS MONITOR ANALYSIS VIEW
                // ═══════════════════════════════════════
                Rectangle {
                    id: bus1553Container
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 8
                    color: colors.graphBg || "#0f172a"
                    clip: true
                    visible: panel.is1553

                    property int currentTab: 0   // 0=Telemetry, 1=Raw Log, 2=Charts, 3=Battery Heatmap
                    property bool syncZoom: false  // sync chart zoom range to heatmap
                    property int rawLogTotalLines: 0
                    property int rawLogTargetLine: 0  // line to scroll to when syncing

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 0

                        // Tab bar
                        Row {
                            Layout.fillWidth: true
                            spacing: 2

                            Repeater {
                                model: [
                                    { label: tr("tab_telemetry"), icon: "fa5s.satellite-dish" },
                                    { label: tr("tab_raw_log"), icon: "fa5s.file-code" },
                                    { label: tr("tab_charts"), icon: "fa5s.chart-line" },
                                    { label: "Bat. Heatmap", icon: "fa5s.th" }
                                ]

                                Rectangle {
                                    required property var modelData
                                    required property int index
                                    width: Math.max(tabLbl.implicitWidth + 48, 110)
                                    height: 36; radius: 8
                                    color: bus1553Container.currentTab === index ? (colors.accent || "#06b6d4") + "30"
                                         : tabMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                    border.color: bus1553Container.currentTab === index ? (colors.accent || "#06b6d4") : "transparent"
                                    border.width: 1

                                    Row {
                                        anchors.centerIn: parent; spacing: 6
                                        Image {
                                            source: iconSource(modelData.icon,
                                                bus1553Container.currentTab === index ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8"), 13)
                                            sourceSize: Qt.size(13, 13); smooth: true
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            id: tabLbl; text: modelData.label
                                            color: bus1553Container.currentTab === index ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
                                            font.pixelSize: 13; font.bold: bus1553Container.currentTab === index
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                    MouseArea {
                                        id: tabMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            bus1553Container.currentTab = index
                                            if (index === 1) rawLogViewer.syncToHK()
                                            if (index === 2) chartsView.loadColumns()
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle { Layout.fillWidth: true; height: 1; color: colors.border || "#334155" }

                        // ── TAB 0: Telemetry ──
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: bus1553Container.currentTab === 0
                            spacing: 0

                        Flickable {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            contentHeight: statsCol.height
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            ScrollBar.vertical: ScrollBar {
                                policy: ScrollBar.AsNeeded
                                contentItem: Rectangle { implicitWidth: 4; radius: 2; color: colors.textSecondary || "#94a3b8"; opacity: 0.4 }
                            }

                            ColumnLayout {
                                id: statsCol
                                width: parent.width
                                spacing: 12

                                property bool statsExpanded: false
                                property bool decodedExpanded: true

                                Item { height: 8 }

                                // ── Section: Estadísticas Generales (collapsible) ──
                                Rectangle {
                                    Layout.fillWidth: true; height: 36; radius: 8
                                    color: colors.surface || "#282840"
                                    border.color: (colors.accent || "#06b6d4") + "25"; border.width: 1

                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 6
                                        Text {
                                            text: statsCol.statsExpanded ? "\u25BC" : "\u25B6"
                                            color: colors.accent || "#06b6d4"; font.pixelSize: 10
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: statsCol.statsExpanded = !statsCol.statsExpanded }
                                        }
                                        Image {
                                            source: iconSource("fa5s.chart-bar", colors.accent || "#06b6d4", 13)
                                            sourceSize: Qt.size(13, 13); smooth: true
                                        }
                                        Text {
                                            text: "Estadísticas Generales"
                                            color: colors.text || "#e2e8f0"; font.pixelSize: 12; font.bold: true
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: statsCol.statsExpanded = !statsCol.statsExpanded }
                                        }
                                        Rectangle {
                                            width: 16; height: 16; radius: 8
                                            color: statsHelpMa.containsMouse ? (colors.accent || "#06b6d4") + "30" : "transparent"
                                            border.color: (colors.textSecondary || "#94a3b8") + "60"; border.width: 1
                                            Text { anchors.centerIn: parent; text: "?"; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 9; font.bold: true }
                                            MouseArea {
                                                id: statsHelpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            }
                                            ToolTip {
                                                visible: statsHelpMa.containsMouse; delay: 300
                                                text: "Resumen del archivo de log 1553:\n• Total de registros y duración\n• Intervalos de tiempo (avg/min/max Δt)\n• Conteo de errores y warnings\n• Tipos de mensaje detectados (HK, FB, CMD…)"
                                                font.pixelSize: 11
                                            }
                                        }
                                        Item { Layout.fillWidth: true }
                                        Text {
                                            visible: !statsCol.statsExpanded
                                            text: {
                                                if (!panel.analysisData || !panel.analysisData.stats) return ""
                                                var s = panel.analysisData.stats
                                                return s.total + " reg  \u00B7  " + s.duration + "  \u00B7  " + s.errors + " err"
                                            }
                                            color: colors.textSecondary || "#94a3b8"; font.pixelSize: 9; font.family: "Consolas"
                                        }
                                    }
                                }

                                // Summary cards
                                GridLayout {
                                    visible: statsCol.statsExpanded
                                    Layout.fillWidth: true
                                    columns: 3
                                    columnSpacing: 10
                                    rowSpacing: 10

                                    Repeater {
                                        model: {
                                            if (!panel.analysisData || !panel.analysisData.stats) return []
                                            var s = panel.analysisData.stats
                                            return [
                                                { label: tr("total_records"), value: s.total.toString(), ico: "fa5s.database" },
                                                { label: tr("duration_label"), value: s.duration, ico: "fa5s.clock" },
                                                { label: tr("avg_dt"), value: s.avg_dt.toFixed(6) + " s", ico: "fa5s.stopwatch" },
                                                { label: tr("min_dt"), value: s.min_dt.toFixed(6) + " s", ico: "fa5s.arrow-down" },
                                                { label: tr("max_dt"), value: s.max_dt.toFixed(6) + " s", ico: "fa5s.arrow-up" },
                                                { label: tr("errors_label"), value: s.errors.toString(), ico: "fa5s.exclamation-circle" },
                                                { label: tr("warnings_label"), value: s.warnings.toString(), ico: "fa5s.exclamation-triangle" },
                                                { label: tr("total_changes_label"), value: (panel.analysisData.total_changes || 0).toString(), ico: "fa5s.exchange-alt" }
                                            ]
                                        }

                                        Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 72
                                            radius: 10
                                            color: (colors.surface || "#282840")

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.margins: 10
                                                spacing: 4

                                                Row {
                                                    spacing: 6
                                                    Image {
                                                        source: iconSource(modelData.ico, colors.accent || "#06b6d4", 13)
                                                        sourceSize: Qt.size(13, 13); smooth: true
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                    Text {
                                                        text: modelData.label
                                                        color: colors.textSecondary || "#94a3b8"
                                                        font.pixelSize: 11
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                }
                                                Text {
                                                    text: modelData.value
                                                    color: colors.text || "#e2e8f0"
                                                    font.pixelSize: 18; font.bold: true
                                                }
                                            }
                                        }
                                    }
                                }

                                ColumnLayout {
                                    visible: statsCol.statsExpanded
                                    Layout.fillWidth: true
                                    spacing: 10

                                    // Message type breakdown title
                                    Text {
                                        text: tr("msg_types")
                                        color: colors.text || "#e2e8f0"
                                        font.pixelSize: 14; font.bold: true
                                        Layout.topMargin: 4
                                    }

                                    Repeater {
                                        model: (panel.analysisData && panel.analysisData.stats) ? panel.analysisData.stats.msg_types : []

                                        Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            height: 36; radius: 8
                                            color: colors.surface || "#282840"

                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                            Text {
                                                text: modelData.type
                                                color: colors.text || "#e2e8f0"
                                                font.pixelSize: 13; font.bold: true
                                                Layout.fillWidth: true
                                            }
                                            Rectangle {
                                                width: countText.implicitWidth + 16; height: 24; radius: 12
                                                color: (colors.accent || "#06b6d4") + "25"
                                                Text {
                                                    id: countText
                                                    anchors.centerIn: parent
                                                    text: modelData.count.toString()
                                                    color: colors.accent || "#06b6d4"
                                                    font.pixelSize: 12; font.bold: true
                                                }
                                            }
                                        }
                                    }
                                }
                                } // end ColumnLayout wrapper for stats+msg_types

                                // ── BMS Battery Dashboard (collapsible) ──
                                Rectangle {
                                    id: bmsDashPanel
                                    Layout.fillWidth: true
                                    visible: panel.batSnapshot !== null && panel.batSnapshot.modules && panel.batSnapshot.modules.length > 0
                                    property bool bmsDashExpanded: true
                                    Layout.preferredHeight: bmsDashExpanded ? bmsDashCol.implicitHeight + 16 : 36
                                    radius: 10
                                    color: (colors.surface || "#282840")
                                    border.color: "#facc1540"; border.width: 1
                                    Layout.topMargin: 8
                                    clip: true

                                    Behavior on Layout.preferredHeight { NumberAnimation { duration: 200; easing.type: Easing.InOutQuad } }

                                    ColumnLayout {
                                        id: bmsDashCol
                                        anchors.fill: parent; anchors.margins: 8
                                        spacing: 6

                                        // Title (clickable to toggle)
                                        RowLayout {
                                            Layout.fillWidth: true; spacing: 8
                                            Text {
                                                text: bmsDashPanel.bmsDashExpanded ? "\u25BC" : "\u25B6"
                                                color: "#facc15"; font.pixelSize: 10
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: bmsDashPanel.bmsDashExpanded = !bmsDashPanel.bmsDashExpanded }
                                            }
                                            Text {
                                                text: "\u26A1 BMS Battery Dashboard"
                                                color: "#facc15"; font.pixelSize: 14; font.bold: true; font.family: "Consolas"
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: bmsDashPanel.bmsDashExpanded = !bmsDashPanel.bmsDashExpanded }
                                            }
                                            Rectangle {
                                                width: 16; height: 16; radius: 8
                                                color: bmsHelpMa.containsMouse ? "#facc1530" : "transparent"
                                                border.color: "#facc1560"; border.width: 1
                                                Text { anchors.centerIn: parent; text: "?"; color: "#facc15"; font.pixelSize: 9; font.bold: true }
                                                MouseArea {
                                                    id: bmsHelpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                }
                                                ToolTip {
                                                    visible: bmsHelpMa.containsMouse; delay: 300
                                                    text: "Panel de resumen BMS (Battery Management System):\n• V avg: Voltaje medio de los 24 módulos\n• I total: Corriente total (negativa = descarga)\n• T max: Temperatura máxima detectada\n• SoC min: Estado de carga mínimo\n• ΔV: Dispersión de voltaje (desequilibrio)\n• Fila inferior: Estadísticas de sesión completa\n\nDatos extraídos del comando F19 (0x0013)"
                                                    font.pixelSize: 11
                                                }
                                            }
                                            Item { Layout.fillWidth: true }
                                            Rectangle {
                                                width: batCycleLabel.implicitWidth + 16; height: 20; radius: 6
                                                color: "#facc1520"
                                                Layout.rightMargin: 4
                                                Text {
                                                    id: batCycleLabel; anchors.centerIn: parent
                                                    text: panel.batSnapshot ? ("Cycle " + (panel.batSnapshot.cycle_index + 1) + "/" + panel.batSnapshot.total_cycles + "  " + panel.batSnapshot.time_str) : ""
                                                    color: "#facc15"; font.pixelSize: 9; font.family: "Consolas"; font.bold: true
                                                }
                                            }
                                        }

                                        // Gauge cards row
                                        RowLayout {
                                            visible: bmsDashPanel.bmsDashExpanded
                                            Layout.fillWidth: true; spacing: 6

                                            Repeater {
                                                model: {
                                                    var a = panel.batSnapshot ? panel.batSnapshot.agg : null
                                                    var st = panel.batStats || {}
                                                    if (!a || a.v_avg === undefined) return []
                                                    return [
                                                        { label: "V avg",    value: a.v_avg.toFixed(1),   unit: "mV",  color: "#22d3ee",
                                                          sub: "\u25B2" + a.v_max.toFixed(0) + "  \u25BC" + a.v_min.toFixed(0),
                                                          warn: a.v_min < 2800 },
                                                        { label: "I total",  value: a.i_total.toFixed(1), unit: "mA",  color: "#60a5fa",
                                                          sub: a.i_total < 0 ? "Descarga" : a.i_total > 10 ? "Carga" : "Idle",
                                                          warn: false },
                                                        { label: "T max",    value: a.t_max.toFixed(1),   unit: "\u00B0C", color: "#fb923c",
                                                          sub: "avg " + a.t_avg.toFixed(1) + "\u00B0C",
                                                          warn: a.t_max > 45 },
                                                        { label: "SoC min",  value: a.soc_min.toFixed(1), unit: "%",   color: "#4ade80",
                                                          sub: "avg " + a.soc_avg.toFixed(1) + "%",
                                                          warn: a.soc_min < 20 },
                                                        { label: "\u0394V",  value: a.v_spread.toFixed(1),unit: "mV",  color: "#a78bfa",
                                                          sub: "Desequilibrio",
                                                          warn: a.v_spread > 400 }
                                                    ]
                                                }

                                                Rectangle {
                                                    required property var modelData
                                                    Layout.fillWidth: true; height: 72; radius: 8
                                                    color: modelData.warn ? "#ef444415" : (colors.graphBg || "#0f172a")
                                                    border.color: modelData.warn ? "#ef444460" : modelData.color + "30"
                                                    border.width: 1

                                                    ColumnLayout {
                                                        anchors.fill: parent; anchors.margins: 6; spacing: 2
                                                        Text {
                                                            text: modelData.label
                                                            color: modelData.color + "90"; font.pixelSize: 9; font.family: "Consolas"; font.bold: true
                                                        }
                                                        RowLayout {
                                                            spacing: 3
                                                            Text {
                                                                text: modelData.value
                                                                color: modelData.warn ? "#f87171" : modelData.color
                                                                font.pixelSize: 18; font.bold: true; font.family: "Consolas"
                                                            }
                                                            Text {
                                                                text: modelData.unit
                                                                color: modelData.color + "70"; font.pixelSize: 10; font.family: "Consolas"
                                                                Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 2
                                                            }
                                                        }
                                                        Text {
                                                            text: modelData.sub
                                                            color: colors.textSecondary || "#64748b"; font.pixelSize: 8; font.family: "Consolas"
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Session stats row (from batStats)
                                        RowLayout {
                                            Layout.fillWidth: true; spacing: 6
                                            visible: bmsDashPanel.bmsDashExpanded && panel.batStats !== null && panel.batStats.total_cycles > 0

                                            Repeater {
                                                model: {
                                                    var st = panel.batStats
                                                    if (!st || !st.total_cycles) return []
                                                    return [
                                                        { label: "V drop",     value: st.v_drop.toFixed(1) + " mV",  color: "#22d3ee" },
                                                        { label: "SoC drop",   value: st.soc_drop.toFixed(1) + " %", color: "#4ade80" },
                                                        { label: "T rise",     value: st.t_rise.toFixed(1) + " \u00B0C", color: "#fb923c" },
                                                        { label: "Weakest",    value: "B" + st.weakest_module,       color: "#f87171" },
                                                        { label: "Cycles",     value: st.total_cycles.toString(),    color: "#a78bfa" }
                                                    ]
                                                }

                                                Rectangle {
                                                    required property var modelData
                                                    Layout.fillWidth: true; height: 36; radius: 6
                                                    color: colors.graphBg || "#0f172a"

                                                    RowLayout {
                                                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 4
                                                        Text {
                                                            text: modelData.label
                                                            color: colors.textSecondary || "#64748b"; font.pixelSize: 9; font.family: "Consolas"
                                                            Layout.fillWidth: true
                                                        }
                                                        Text {
                                                            text: modelData.value
                                                            color: modelData.color; font.pixelSize: 11; font.family: "Consolas"; font.bold: true
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // ── Battery Module Grid (24 modules) ──
                                Rectangle {
                                    id: batGridPanel
                                    Layout.fillWidth: true
                                    visible: panel.batSnapshot !== null && panel.batSnapshot.modules && panel.batSnapshot.modules.length > 0
                                    Layout.preferredHeight: batGridExpanded ? batGridCol.implicitHeight + 16 : 36
                                    radius: 10
                                    color: (colors.surface || "#282840")
                                    border.color: "#22d3ee30"; border.width: 1
                                    Layout.topMargin: 4
                                    clip: true
                                    property bool batGridExpanded: true

                                    Behavior on Layout.preferredHeight { NumberAnimation { duration: 200; easing.type: Easing.InOutQuad } }

                                    ColumnLayout {
                                        id: batGridCol
                                        anchors.fill: parent; anchors.margins: 8
                                        spacing: 2

                                        // Collapsible header
                                        RowLayout {
                                            Layout.fillWidth: true; spacing: 6
                                            Text {
                                                text: batGridPanel.batGridExpanded ? "\u25BC" : "\u25B6"
                                                color: "#22d3ee"; font.pixelSize: 10
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: batGridPanel.batGridExpanded = !batGridPanel.batGridExpanded }
                                            }
                                            Text {
                                                text: "\u26A1 Battery Modules (24)   \u00B7   F19 Get All Cell Info"
                                                color: "#22d3ee"; font.pixelSize: 11; font.bold: true; font.family: "Consolas"
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: batGridPanel.batGridExpanded = !batGridPanel.batGridExpanded }
                                            }
                                            Rectangle {
                                                width: 16; height: 16; radius: 8
                                                color: batGridHelpMa.containsMouse ? "#22d3ee30" : "transparent"
                                                border.color: "#22d3ee60"; border.width: 1
                                                Text { anchors.centerIn: parent; text: "?"; color: "#22d3ee"; font.pixelSize: 9; font.bold: true }
                                                MouseArea {
                                                    id: batGridHelpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                }
                                                ToolTip {
                                                    visible: batGridHelpMa.containsMouse; delay: 300
                                                    text: "Tabla detallada de los 24 módulos de batería:\n• Voltage (mV): V = raw / 15\n• Current (mA): I = (raw − 32760) / 9.1\n• Temperature (°C): T = (raw − 19500) / 0.65\n• SoC (%): byte bajo de word 3 / 2.5\n• SOHC (%): byte alto de word 3 / 2.5\n• SOHR (%): byte alto de word 4 / 2.5\n\nDatos multi-bloque SA15-18, código 0x0013"
                                                    font.pixelSize: 11
                                                }
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: "Fórmulas:  V=raw/15   I=(raw\u221232760)/9.1   T=(raw\u221219500)/0.65   SoC,SOHC,SOHR=byte/2.5"
                                                color: "#facc1560"; font.pixelSize: 7; font.family: "Consolas"; font.italic: true
                                                visible: batGridPanel.batGridExpanded
                                            }
                                        }

                                        // Grid content (only when expanded)
                                        Column {
                                            Layout.fillWidth: true
                                            visible: batGridPanel.batGridExpanded
                                            spacing: 0

                                            // Header row
                                            Row {
                                                spacing: 0
                                                Rectangle {
                                                    width: 36; height: 22; color: "transparent"
                                                    Text { anchors.centerIn: parent; text: "#"; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 9; font.family: "Consolas"; font.bold: true }
                                                }
                                                Repeater {
                                                    model: panel.batSnapshot && panel.batSnapshot.modules && panel.batSnapshot.modules.length > 0
                                                         ? panel.batSnapshot.modules[0].fields : []
                                                    Rectangle {
                                                        required property var modelData
                                                        property bool isWide: modelData.name === "Voltage" || modelData.name === "Current" || modelData.name === "Temperature"
                                                        width: isWide ? 90 : 60; height: 22; color: "transparent"
                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: modelData.name + (modelData.unit ? " (" + modelData.unit + ")" : "")
                                                            color: colors.textSecondary || "#94a3b8"; font.pixelSize: 8; font.family: "Consolas"; font.bold: true
                                                        }
                                                    }
                                                }
                                            }
                                            Rectangle { width: parent.width; height: 1; color: (colors.border || "#334155") + "30" }

                                            // Module rows
                                            Repeater {
                                                model: panel.batSnapshot ? panel.batSnapshot.modules : []
                                                Row {
                                                    id: telBatRow
                                                    required property var modelData
                                                    required property int index
                                                    spacing: 0
                                                    Rectangle {
                                                        width: 36; height: 22
                                                        color: telBatRow.index % 2 === 0 ? (colors.graphBg || "#1e293b") + "40" : "transparent"
                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: ("0" + telBatRow.modelData.module).slice(-2)
                                                            color: "#60a5fa"; font.pixelSize: 9; font.family: "Consolas"; font.bold: true
                                                        }
                                                    }
                                                    Repeater {
                                                        model: telBatRow.modelData.fields
                                                        Rectangle {
                                                            required property var modelData
                                                            property bool isWide: modelData.name === "Voltage" || modelData.name === "Current" || modelData.name === "Temperature"
                                                            width: isWide ? 90 : 60; height: 22
                                                            color: {
                                                                var base = telBatRow.index % 2 === 0 ? (colors.graphBg || "#1e293b") + "40" : "transparent"
                                                                // Alarm highlighting
                                                                if (modelData.name === "Voltage" && modelData.numeric < 2800) return "#ef444420"
                                                                if (modelData.name === "Temperature" && modelData.numeric > 45) return "#ef444420"
                                                                if (modelData.name === "SoC" && modelData.numeric < 20) return "#f59e0b20"
                                                                return base
                                                            }
                                                            Text {
                                                                anchors.centerIn: parent
                                                                text: modelData.value
                                                                color: modelData.name === "Temperature" ? "#fb923c"
                                                                     : modelData.name === "SoC" ? "#4ade80"
                                                                     : modelData.name === "SOHC" || modelData.name === "SOHR" ? "#a78bfa"
                                                                     : modelData.name === "Current" ? "#60a5fa"
                                                                     : "#22d3ee"
                                                                font.pixelSize: 9; font.family: "Consolas"
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // ── Section: Telemetría Decodificada (collapsible) ──
                                Rectangle {
                                    Layout.fillWidth: true; height: 36; radius: 8
                                    color: colors.surface || "#282840"
                                    border.color: (colors.accent || "#06b6d4") + "25"; border.width: 1
                                    Layout.topMargin: 8
                                    visible: panel.hkCount > 0

                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 6
                                        Text {
                                            text: statsCol.decodedExpanded ? "\u25BC" : "\u25B6"
                                            color: colors.accent || "#06b6d4"; font.pixelSize: 10
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: statsCol.decodedExpanded = !statsCol.decodedExpanded }
                                        }
                                        Image {
                                            source: iconSource("fa5s.satellite-dish", colors.accent || "#06b6d4", 13)
                                            sourceSize: Qt.size(13, 13); smooth: true
                                        }
                                        Text {
                                            text: "Telemetr\u00eda Decodificada ICD"
                                            color: colors.text || "#e2e8f0"; font.pixelSize: 12; font.bold: true
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: statsCol.decodedExpanded = !statsCol.decodedExpanded }
                                        }
                                        Rectangle {
                                            width: 16; height: 16; radius: 8
                                            color: decodedHelpMa.containsMouse ? (colors.accent || "#06b6d4") + "30" : "transparent"
                                            border.color: (colors.textSecondary || "#94a3b8") + "60"; border.width: 1
                                            Text { anchors.centerIn: parent; text: "?"; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 9; font.bold: true }
                                            MouseArea {
                                                id: decodedHelpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            }
                                            ToolTip {
                                                visible: decodedHelpMa.containsMouse; delay: 300
                                                text: "Telemetría HK (Housekeeping) decodificada según ICD:\n• Campos numéricos: SoC batería, SoH, corriente\n  recomendada, dispersiones (SoC, SoH, Temp)\n• Campos de estado: Status batería, dominio,\n  BMS status, balance status\n• Flags de error: 11 bits de batería + 2 de BMS\n• Sparklines: tendencia temporal de cada campo\n\nNavegue con el slider inferior entre snapshots HK"
                                                font.pixelSize: 11
                                            }
                                        }
                                        Item { Layout.fillWidth: true }
                                        Text {
                                            visible: !statsCol.decodedExpanded
                                            text: (panel.hkIndex + 1) + " / " + panel.hkCount + " HK"
                                            color: colors.textSecondary || "#94a3b8"; font.pixelSize: 9; font.family: "Consolas"
                                        }
                                    }
                                }

                                // ICD Decoded Telemetry Navigator — (moved to fixed bottom bar)

                                // ── Battery Sparkline Cards (aggregate time-series) ──
                                Repeater {
                                    model: {
                                        if (!statsCol.decodedExpanded) return []
                                        var ts = panel.batTimeSeries
                                        if (!ts || !ts.count || ts.count < 2) return []
                                        var agg = panel.batSnapshot ? panel.batSnapshot.agg : null
                                        return [
                                            { key: "v_avg",    label: "Voltage avg",     unit: "mV",  color: "#22d3ee", icon: "\u26A1",
                                              current: agg ? agg.v_avg.toFixed(1) : "--",
                                              extra: agg ? ("\u25B2" + agg.v_max.toFixed(0) + "  \u25BC" + agg.v_min.toFixed(0)) : "",
                                              series: ts.v_avg, cursor: ts.v_avg },
                                            { key: "v_spread", label: "\u0394V Desequilibrio", unit: "mV", color: "#a78bfa", icon: "\u2194",
                                              current: agg ? agg.v_spread.toFixed(1) : "--",
                                              extra: "",
                                              series: ts.v_spread, cursor: ts.v_spread },
                                            { key: "i_total",  label: "Current total",   unit: "mA",  color: "#60a5fa", icon: "\u21C6",
                                              current: agg ? agg.i_total.toFixed(1) : "--",
                                              extra: agg ? (agg.i_total < 0 ? "Descarga" : agg.i_total > 10 ? "Carga" : "Idle") : "",
                                              series: ts.i_total, cursor: ts.i_total },
                                            { key: "t_max",    label: "Temperature max",  unit: "\u00B0C", color: "#fb923c", icon: "\uD83C\uDF21",
                                              current: agg ? agg.t_max.toFixed(1) : "--",
                                              extra: agg ? ("avg " + agg.t_avg.toFixed(1) + "\u00B0C") : "",
                                              series: ts.t_max, cursor: ts.t_max },
                                            { key: "soc_min",  label: "SoC min",          unit: "%",   color: "#4ade80", icon: "\uD83D\uDD0B",
                                              current: agg ? agg.soc_min.toFixed(1) : "--",
                                              extra: agg ? ("avg " + agg.soc_avg.toFixed(1) + "%") : "",
                                              series: ts.soc_min, cursor: ts.soc_min },
                                            { key: "sohc_min", label: "SOHC min",         unit: "%",   color: "#e879f9", icon: "\u2665",
                                              current: agg ? agg.sohc_min.toFixed(1) : "--",
                                              extra: "",
                                              series: ts.sohc_min, cursor: ts.sohc_min }
                                        ]
                                    }

                                    Rectangle {
                                        required property var modelData
                                        required property int index
                                        Layout.fillWidth: true
                                        height: batSparkCol.implicitHeight
                                        radius: 8
                                        color: colors.surface || "#282840"
                                        border.color: modelData.color + "25"; border.width: 1

                                        ColumnLayout {
                                            id: batSparkCol
                                            anchors.left: parent.left; anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: 8
                                            spacing: 2

                                            // Header row: icon + label + value + unit + extra
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: 6
                                                Text {
                                                    text: modelData.icon
                                                    font.pixelSize: 12
                                                }
                                                Text {
                                                    text: modelData.label
                                                    color: modelData.color
                                                    font.pixelSize: 11; font.bold: true; font.family: "Consolas"
                                                }
                                                Item { Layout.fillWidth: true }
                                                Text {
                                                    text: modelData.current + " " + modelData.unit
                                                    color: modelData.color
                                                    font.pixelSize: 14; font.bold: true; font.family: "Consolas"
                                                }
                                                Text {
                                                    visible: modelData.extra !== ""
                                                    text: modelData.extra
                                                    color: "#64748b"; font.pixelSize: 9; font.family: "Consolas"
                                                }
                                            }

                                            // Sparkline canvas
                                            Canvas {
                                                id: batSparkCanvas
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 40

                                                property var seriesData: modelData.series
                                                property string lineColor: modelData.color
                                                property real cursorPos: panel.batSnapshot && panel.batTimeSeries && panel.batTimeSeries.count > 1
                                                    ? panel.batSnapshot.cycle_index / (panel.batTimeSeries.total_cycles - 1)
                                                    : 0.5

                                                onCursorPosChanged: requestPaint()
                                                onSeriesDataChanged: requestPaint()

                                                onPaint: {
                                                    var ctx = getContext("2d")
                                                    var w = width, h = height
                                                    ctx.clearRect(0, 0, w, h)

                                                    var vals = seriesData
                                                    if (!vals || vals.length < 2) return
                                                    var n = vals.length

                                                    var vmin = vals[0], vmax = vals[0]
                                                    for (var i = 1; i < n; i++) {
                                                        if (vals[i] < vmin) vmin = vals[i]
                                                        if (vals[i] > vmax) vmax = vals[i]
                                                    }
                                                    var range = vmax - vmin
                                                    if (range === 0) range = 1

                                                    var pad = 3
                                                    var plotH = h - pad * 2
                                                    var plotW = w - 2

                                                    // Fill area
                                                    ctx.fillStyle = lineColor + "18"
                                                    ctx.beginPath()
                                                    ctx.moveTo(1, h - pad)
                                                    for (var j = 0; j < n; j++) {
                                                        var fx = 1 + (j / (n - 1)) * plotW
                                                        var fy = pad + plotH - ((vals[j] - vmin) / range) * plotH
                                                        ctx.lineTo(fx, fy)
                                                    }
                                                    ctx.lineTo(1 + plotW, h - pad)
                                                    ctx.closePath()
                                                    ctx.fill()

                                                    // Line
                                                    ctx.strokeStyle = lineColor
                                                    ctx.lineWidth = 1.5
                                                    ctx.beginPath()
                                                    for (var k = 0; k < n; k++) {
                                                        var lx = 1 + (k / (n - 1)) * plotW
                                                        var ly = pad + plotH - ((vals[k] - vmin) / range) * plotH
                                                        if (k === 0) ctx.moveTo(lx, ly)
                                                        else ctx.lineTo(lx, ly)
                                                    }
                                                    ctx.stroke()

                                                    // Cursor line
                                                    var cx = 1 + cursorPos * plotW
                                                    ctx.strokeStyle = (colors.danger || "#ef4444")
                                                    ctx.lineWidth = 1.5
                                                    ctx.beginPath()
                                                    ctx.moveTo(cx, 0)
                                                    ctx.lineTo(cx, h)
                                                    ctx.stroke()

                                                    // Cursor dot
                                                    var ci = Math.round(cursorPos * (n - 1))
                                                    if (ci >= 0 && ci < n) {
                                                        var dotY = pad + plotH - ((vals[ci] - vmin) / range) * plotH
                                                        ctx.fillStyle = colors.danger || "#ef4444"
                                                        ctx.beginPath()
                                                        ctx.arc(cx, dotY, 3.5, 0, 2 * Math.PI)
                                                        ctx.fill()
                                                    }

                                                    // Min/Max labels
                                                    ctx.fillStyle = "#64748b"
                                                    ctx.font = "8px Consolas"
                                                    ctx.textAlign = "left"
                                                    ctx.fillText(vmax.toFixed(1), 3, pad + 6)
                                                    ctx.fillText(vmin.toFixed(1), 3, h - pad - 1)
                                                }

                                                Component.onCompleted: requestPaint()
                                            }
                                        }
                                    }
                                }

                                // Decoded HK fields from current snapshot
                                Repeater {
                                    model: statsCol.decodedExpanded ? hkFieldsModel : 0

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0

                                        Rectangle {
                                            id: fieldCard
                                            Layout.fillWidth: true
                                            height: 38; radius: 8
                                            color: model.suppressed ? (colors.surface || "#282840")
                                                 : model.changed ? (colors.danger || "#ef4444") + "18"
                                                 : (colors.surface || "#282840")
                                            border.color: model.changed && !model.suppressed ? (colors.danger || "#ef4444") + "50" : "transparent"
                                            border.width: model.changed && !model.suppressed ? 1 : 0

                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                                spacing: 8

                                                // Change indicator dot
                                                Rectangle {
                                                    width: 6; height: 6; radius: 3
                                                    color: model.suppressed ? "#6b728060" : model.changed ? (colors.danger || "#ef4444") : "transparent"
                                                    Layout.alignment: Qt.AlignVCenter
                                                }

                                                Text {
                                                    text: model.name
                                                    color: colors.text || "#e2e8f0"
                                                    font.pixelSize: 13; font.bold: true
                                                    Layout.preferredWidth: 210
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    text: model.value
                                                    color: model.suppressed ? "#6b7280"
                                                           : model.type === "flag"
                                                             ? (model.value === "YES" ? (colors.danger || "#ef4444") : "#10b981")
                                                             : model.type === "enum"
                                                               ? (colors.accent || "#06b6d4")
                                                               : (colors.text || "#e2e8f0")
                                                    font.pixelSize: 13; font.bold: !model.suppressed
                                                    font.italic: model.suppressed || false
                                                    font.family: "Consolas"
                                                    Layout.fillWidth: true
                                                }

                                                // Type badge
                                                Rectangle {
                                                    width: typeBadge.implicitWidth + 10; height: 20; radius: 4
                                                    color: model.type === "enum" ? (colors.accent || "#06b6d4") + "20"
                                                         : model.type === "flag" ? "#f59e0b20"
                                                         : "#10b98120"
                                                    Text {
                                                        id: typeBadge; anchors.centerIn: parent
                                                        text: model.type === "enum" ? "ENUM" : model.type === "flag" ? "FLAG" : "NUM"
                                                        color: model.type === "enum" ? (colors.accent || "#06b6d4")
                                                             : model.type === "flag" ? "#f59e0b"
                                                             : "#10b981"
                                                        font.pixelSize: 9; font.bold: true
                                                    }
                                                }

                                                Rectangle {
                                                    width: rawHexLabel2.implicitWidth + 12; height: 22; radius: 6
                                                    color: (colors.surface || "#282840")
                                                    border.color: (colors.border || "#334155")
                                                    border.width: 1
                                                    Text {
                                                        id: rawHexLabel2; anchors.centerIn: parent
                                                        text: model.raw_hex
                                                        color: colors.text || "#e2e8f0"
                                                        font.pixelSize: 10; font.family: "Consolas"
                                                    }
                                                }

                                                // Bit-map toggle button
                                                Rectangle {
                                                    id: bitMapToggleBtn
                                                    width: 28; height: 22; radius: 6
                                                    property bool expanded: false
                                                    color: expanded ? "#f59e0b" : "#f59e0b30"
                                                    border.color: expanded ? "#f59e0b" : "#f59e0b60"
                                                    border.width: 1

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: bitMapToggleBtn.expanded ? "\u25BC" : "\u229e"
                                                        color: bitMapToggleBtn.expanded ? "#1e1e2e" : "#f59e0b"
                                                        font.pixelSize: 11; font.bold: true
                                                    }

                                                    MouseArea {
                                                        id: bitMapToggleMA
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: bitMapToggleBtn.expanded = !bitMapToggleBtn.expanded
                                                    }

                                                    ToolTip {
                                                        visible: bitMapToggleMA.containsMouse
                                                        text: bitMapToggleBtn.expanded ? "Ocultar mapa de bits" : "Mostrar mapa de bits"
                                                        delay: 400
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: fieldHoverArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                z: -1
                                            }

                                            ToolTip {
                                                visible: fieldHoverArea.containsMouse
                                                text: model.tooltip || ""
                                                delay: 300
                                                contentItem: Text {
                                                    text: model.tooltip || ""
                                                    color: colors.text || "#e2e8f0"
                                                    font.pixelSize: 12; font.family: "Consolas"
                                                    lineHeight: 1.3
                                                }
                                                background: Rectangle {
                                                    color: colors.surface || "#282840"
                                                    border.color: colors.border || "#334155"
                                                    border.width: 1; radius: 8
                                                }
                                            }
                                        }

                                        // Sparkline
                                        Canvas {
                                            id: sparkCanvas
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 32
                                            Layout.leftMargin: 4; Layout.rightMargin: 4

                                            property int fieldIndex: model.index
                                            property real cursorPos: panel.hkCount > 1 ? panel.hkIndex / (panel.hkCount - 1) : 0.5

                                            onCursorPosChanged: requestPaint()

                                            onPaint: {
                                                var ctx = getContext("2d")
                                                var w = width, h = height
                                                ctx.clearRect(0, 0, w, h)

                                                var ts = panel.hkTimeSeries
                                                if (!ts || !ts.series || fieldIndex >= ts.series.length) return

                                                var serie = ts.series[fieldIndex]
                                                var vals = serie.values
                                                var n = vals.length
                                                if (n < 2) return

                                                // Find min/max for scaling
                                                var vmin = vals[0], vmax = vals[0]
                                                for (var i = 1; i < n; i++) {
                                                    if (vals[i] < vmin) vmin = vals[i]
                                                    if (vals[i] > vmax) vmax = vals[i]
                                                }
                                                var range = vmax - vmin
                                                if (range === 0) range = 1

                                                var pad = 3
                                                var plotH = h - pad * 2
                                                var plotW = w - 2

                                                // Draw sparkline
                                                var accentColor = colors.accent || "#06b6d4"

                                                // Fill area under curve
                                                ctx.fillStyle = accentColor + "18"
                                                ctx.beginPath()
                                                ctx.moveTo(1, h - pad)
                                                var fillPrevY = pad + plotH
                                                for (var j = 0; j < n; j++) {
                                                    var px = 1 + (j / (n - 1)) * plotW
                                                    var py = pad + plotH - ((vals[j] - vmin) / range) * plotH
                                                    if (serie.type === "flag" || serie.type === "enum") {
                                                        if (j > 0) ctx.lineTo(px, fillPrevY)
                                                        ctx.lineTo(px, py)
                                                        fillPrevY = py
                                                    } else {
                                                        ctx.lineTo(px, py)
                                                    }
                                                }
                                                ctx.lineTo(1 + plotW, h - pad)
                                                ctx.closePath()
                                                ctx.fill()

                                                // Draw line
                                                ctx.strokeStyle = accentColor
                                                ctx.lineWidth = 1.2
                                                ctx.beginPath()
                                                var prevLy = pad + plotH
                                                for (var k = 0; k < n; k++) {
                                                    var lx = 1 + (k / (n - 1)) * plotW
                                                    var ly = pad + plotH - ((vals[k] - vmin) / range) * plotH
                                                    if (serie.type === "flag" || serie.type === "enum") {
                                                        if (k > 0) {
                                                            ctx.lineTo(lx, prevLy)
                                                        }
                                                        if (k === 0) ctx.moveTo(lx, ly)
                                                        else ctx.lineTo(lx, ly)
                                                        prevLy = ly
                                                    } else {
                                                        if (k === 0) ctx.moveTo(lx, ly)
                                                        else ctx.lineTo(lx, ly)
                                                    }
                                                }
                                                ctx.stroke()

                                                // Cursor line
                                                var cx = 1 + cursorPos * plotW
                                                ctx.strokeStyle = (colors.danger || "#ef4444")
                                                ctx.lineWidth = 1.5
                                                ctx.beginPath()
                                                ctx.moveTo(cx, 0)
                                                ctx.lineTo(cx, h)
                                                ctx.stroke()

                                                // Cursor dot
                                                var ci_idx = Math.round(cursorPos * (n - 1))
                                                if (ci_idx >= 0 && ci_idx < n) {
                                                    var dotY = pad + plotH - ((vals[ci_idx] - vmin) / range) * plotH
                                                    ctx.fillStyle = colors.danger || "#ef4444"
                                                    ctx.beginPath()
                                                    ctx.arc(cx, dotY, 3, 0, 2 * Math.PI)
                                                    ctx.fill()
                                                }
                                            }

                                            Component.onCompleted: requestPaint()
                                        }

                                        // ── Collapsible Bit-Map Panel (lazy-loaded) ──
                                        Loader {
                                            id: bitMapLoader
                                            Layout.fillWidth: true
                                            active: bitMapToggleBtn.expanded
                                            visible: bitMapToggleBtn.expanded
                                            Layout.leftMargin: 4; Layout.rightMargin: 4

                                            // Refresh data when loader activates or data is stale
                                            onActiveChanged: {
                                                if (active && panel.bitMapStale) {
                                                    panel.bitMapData = graphManager.getBitMapData(panel.graphId, panel.hkIndex)
                                                    panel.bitMapStale = false
                                                }
                                            }

                                            sourceComponent: Rectangle {
                                                id: bitMapPanel
                                                implicitHeight: bitMapContent.implicitHeight + 16
                                                radius: 8
                                                color: (colors.background || "#1e1e2e") + "C0"
                                                border.color: (colors.border || "#334155") + "60"
                                                border.width: 1
                                                clip: true

                                                Column {
                                                    id: bitMapContent
                                                    anchors.left: parent.left; anchors.right: parent.right
                                                    anchors.top: parent.top
                                                    anchors.margins: 8
                                                    spacing: 3

                                                    property int activeFieldIdx: model.index
                                                    property var bmData: panel.bitMapData
                                                    property bool wordMode: false

                                                    // Helper: get fields touching a given word
                                                    function fieldsForWord(wIdx) {
                                                        var flds = bmData ? bmData.fields : []
                                                        var res = []
                                                        var ws = wIdx * 16, we = ws + 16
                                                        for (var i = 0; i < flds.length; i++) {
                                                            var f = flds[i]
                                                            var fs = f.offset, fe = fs + f.length
                                                            if (fs < we && fe > ws) {
                                                                res.push({
                                                                    name: f.name, color: f.color,
                                                                    decoded: f.decoded, raw_hex: f.raw_hex,
                                                                    type: f.type, suppressed: f.suppressed || false,
                                                                    localStart: Math.max(fs - ws, 0),
                                                                    localEnd: Math.min(fe - ws, 16),
                                                                    fieldIdx: i,
                                                                    isActive: i === bitMapContent.activeFieldIdx
                                                                })
                                                            }
                                                        }
                                                        return res
                                                    }

                                                    // Header
                                                    Row {
                                                        spacing: 6
                                                        Text {
                                                            text: bitMapContent.wordMode ? "\u2630 WORD MAP" : "\u229e BIT MAP"
                                                            color: colors.accent || "#06b6d4"
                                                            font.pixelSize: 10; font.bold: true; font.family: "Consolas"
                                                        }
                                                        Text {
                                                            text: "\u2014 " + model.name
                                                            color: colors.textSecondary || "#94a3b8"
                                                            font.pixelSize: 10; font.family: "Consolas"
                                                        }
                                                        Item { width: 8; height: 1 }
                                                        Rectangle {
                                                            width: viewToggleLabel.implicitWidth + 14; height: 18; radius: 4
                                                            color: bitMapContent.wordMode ? "#8b5cf630" : "#f59e0b30"
                                                            border.color: bitMapContent.wordMode ? "#8b5cf660" : "#f59e0b60"
                                                            border.width: 1
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            Text {
                                                                id: viewToggleLabel; anchors.centerIn: parent
                                                                text: bitMapContent.wordMode ? "\u25a6 Bits" : "\u2630 Words"
                                                                color: bitMapContent.wordMode ? "#8b5cf6" : "#f59e0b"
                                                                font.pixelSize: 9; font.bold: true; font.family: "Consolas"
                                                            }
                                                            MouseArea {
                                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                                onClicked: bitMapContent.wordMode = !bitMapContent.wordMode
                                                            }
                                                        }
                                                    }

                                                    // ── BIT VIEW (original) ──
                                                    Column {
                                                        visible: !bitMapContent.wordMode
                                                        width: parent.width
                                                        spacing: 3

                                                    // Word rows
                                                    Repeater {
                                                        model: bitMapContent.bmData ? bitMapContent.bmData.words : []

                                                        Row {
                                                            id: wordRow
                                                            required property var modelData
                                                            required property int index
                                                            spacing: 2

                                                            // DW label
                                                            Text {
                                                                text: "DW" + wordRow.index
                                                                color: (colors.textSecondary || "#94a3b8") + "90"
                                                                font.pixelSize: 9; font.family: "Consolas"; font.bold: true
                                                                width: 28
                                                                horizontalAlignment: Text.AlignRight
                                                                anchors.verticalCenter: parent.verticalCenter
                                                            }

                                                            Item { width: 4; height: 1 }

                                                            // 16 bit cells
                                                            Repeater {
                                                                model: wordRow.modelData.bits

                                                                Rectangle {
                                                                    id: bitCell
                                                                    required property var modelData
                                                                    required property int index

                                                                    property bool isActiveField: modelData.field_idx === bitMapContent.activeFieldIdx
                                                                    property bool isReserved: modelData.is_reserved
                                                                    property string fieldColor: modelData.field_color
                                                                    property bool isSuppressed: modelData.suppressed || false

                                                                    width: Math.max(12, (bitMapPanel.width - 90) / 16)
                                                                    height: 16
                                                                    radius: 2

                                                                    color: isReserved ? "#33333380"
                                                                         : isSuppressed ? "#6b728035"
                                                                         : isActiveField ? fieldColor + "90"
                                                                         : fieldColor + "35"
                                                                    border.color: isSuppressed ? "#6b728060"
                                                                                : isActiveField ? fieldColor : "transparent"
                                                                    border.width: isActiveField && !isSuppressed ? 1.5 : isSuppressed ? 0.5 : 0

                                                                    // Subtle pulse for active field
                                                                    SequentialAnimation on opacity {
                                                                        running: bitCell.isActiveField && !bitCell.isSuppressed
                                                                        loops: Animation.Infinite
                                                                        NumberAnimation { to: 0.75; duration: 800; easing.type: Easing.InOutSine }
                                                                        NumberAnimation { to: 1.0; duration: 800; easing.type: Easing.InOutSine }
                                                                    }

                                                                    Text {
                                                                        anchors.centerIn: parent
                                                                        text: bitCell.modelData.value.toString()
                                                                        color: bitCell.isSuppressed ? "#6b7280"
                                                                             : bitCell.isActiveField ? "#ffffff"
                                                                             : bitCell.isReserved ? "#666666"
                                                                             : "#e0e0e0"
                                                                        font.pixelSize: 8; font.family: "Consolas"; font.bold: bitCell.isActiveField && !bitCell.isSuppressed
                                                                    }

                                                                    // Separator every 4 bits
                                                                    Rectangle {
                                                                        visible: (bitCell.index > 0) && (bitCell.index % 4 === 0)
                                                                        anchors.left: parent.left; anchors.leftMargin: -1
                                                                        anchors.top: parent.top; anchors.bottom: parent.bottom
                                                                        width: 1
                                                                        color: (colors.border || "#334155") + "80"
                                                                    }

                                                                    MouseArea {
                                                                        id: bitHoverArea
                                                                        anchors.fill: parent
                                                                        hoverEnabled: true
                                                                    }

                                                                    ToolTip {
                                                                        visible: bitHoverArea.containsMouse
                                                                        delay: 200
                                                                        contentItem: Column {
                                                                            spacing: 2
                                                                            Text {
                                                                                text: bitCell.modelData.field_name
                                                                                color: bitCell.isSuppressed ? "#6b7280" : bitCell.fieldColor
                                                                                font.pixelSize: 11; font.bold: true; font.family: "Consolas"
                                                                            }
                                                                            Text {
                                                                                visible: bitCell.isSuppressed
                                                                                text: "\u26a0 No válido (patrón de inicialización)"
                                                                                color: "#f59e0b"
                                                                                font.pixelSize: 10; font.italic: true; font.family: "Consolas"
                                                                            }
                                                                            Text {
                                                                                text: "DW" + wordRow.index + " bit " + bitCell.index + "  (offset " + bitCell.modelData.offset + ")"
                                                                                color: colors.textSecondary || "#94a3b8"
                                                                                font.pixelSize: 10; font.family: "Consolas"
                                                                            }
                                                                            Text {
                                                                                text: "Bit: " + bitCell.modelData.value
                                                                                color: colors.text || "#e2e8f0"
                                                                                font.pixelSize: 10; font.family: "Consolas"
                                                                            }
                                                                            Text {
                                                                                visible: !bitCell.isReserved && bitCell.modelData.field_decoded !== undefined
                                                                                text: "Valor: " + (bitCell.modelData.field_decoded || "")
                                                                                color: colors.accent || "#06b6d4"
                                                                                font.pixelSize: 10; font.bold: true; font.family: "Consolas"
                                                                            }
                                                                            Text {
                                                                                visible: !bitCell.isReserved && bitCell.modelData.field_type !== undefined
                                                                                text: "Tipo: " + (bitCell.modelData.field_type || "")
                                                                                color: (colors.textSecondary || "#94a3b8") + "90"
                                                                                font.pixelSize: 9; font.family: "Consolas"
                                                                            }
                                                                        }
                                                                        background: Rectangle {
                                                                            color: colors.surface || "#282840"
                                                                            border.color: bitCell.fieldColor
                                                                            border.width: 1; radius: 6
                                                                        }
                                                                    }
                                                                }
                                                            }

                                                            Item { width: 4; height: 1 }

                                                            // Hex value for the word
                                                            Text {
                                                                text: wordRow.modelData.hex
                                                                color: (colors.textSecondary || "#94a3b8") + "80"
                                                                font.pixelSize: 9; font.family: "Consolas"
                                                                anchors.verticalCenter: parent.verticalCenter
                                                            }
                                                        }
                                                    }

                                                    // Legend row
                                                    Flow {
                                                        width: parent.width
                                                        spacing: 6
                                                        topPadding: 4

                                                        Repeater {
                                                            model: bitMapContent.bmData ? bitMapContent.bmData.fields : []

                                                            Row {
                                                                required property var modelData
                                                                required property int index
                                                                spacing: 3

                                                                Rectangle {
                                                                    width: 8; height: 8; radius: 2
                                                                    color: modelData.color
                                                                    opacity: index === bitMapContent.activeFieldIdx ? 1.0 : 0.5
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                }
                                                                Text {
                                                                    text: modelData.name
                                                                    color: index === bitMapContent.activeFieldIdx
                                                                           ? (colors.text || "#e2e8f0")
                                                                           : (colors.textSecondary || "#94a3b8") + "80"
                                                                    font.pixelSize: 8; font.family: "Consolas"
                                                                    font.bold: index === bitMapContent.activeFieldIdx
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                }
                                                            }
                                                        }

                                                        // Reserved legend
                                                        Row {
                                                            spacing: 3
                                                            Rectangle {
                                                                width: 8; height: 8; radius: 2
                                                                color: "#555555"
                                                                anchors.verticalCenter: parent.verticalCenter
                                                            }
                                                            Text {
                                                                text: "Reserved"
                                                                color: (colors.textSecondary || "#94a3b8") + "60"
                                                                font.pixelSize: 8; font.family: "Consolas"; font.italic: true
                                                                anchors.verticalCenter: parent.verticalCenter
                                                            }
                                                        }
                                                    }
                                                    } // end BIT VIEW Column

                                                    // ── WORD VIEW ──
                                                    Column {
                                                        visible: bitMapContent.wordMode
                                                        width: parent.width
                                                        spacing: 6

                                                        Repeater {
                                                            model: bitMapContent.bmData ? bitMapContent.bmData.words.length : 0

                                                            Rectangle {
                                                                id: wordCard
                                                                required property int index
                                                                width: parent.width
                                                                implicitHeight: wordCardCol.implicitHeight + 14
                                                                radius: 6
                                                                color: (colors.surface || "#282840") + "80"
                                                                border.color: (colors.border || "#334155") + "40"
                                                                border.width: 1

                                                                property var wordData: bitMapContent.bmData.words[index]
                                                                property var wordFields: bitMapContent.fieldsForWord(index)

                                                                Column {
                                                                    id: wordCardCol
                                                                    anchors.left: parent.left; anchors.right: parent.right
                                                                    anchors.top: parent.top
                                                                    anchors.margins: 8
                                                                    spacing: 4

                                                                    // Word header: DWn | hex | binary nibbles
                                                                    Row {
                                                                        spacing: 10
                                                                        Text {
                                                                            text: "DW" + wordCard.index
                                                                            color: colors.accent || "#06b6d4"
                                                                            font.pixelSize: 12; font.bold: true; font.family: "Consolas"
                                                                            width: 32
                                                                        }
                                                                        Text {
                                                                            text: wordCard.wordData ? wordCard.wordData.hex : ""
                                                                            color: colors.text || "#e2e8f0"
                                                                            font.pixelSize: 12; font.bold: true; font.family: "Consolas"
                                                                            width: 58
                                                                        }
                                                                        // Binary with nibble separators
                                                                        Text {
                                                                            property int wv: {
                                                                                if (!wordCard.wordData) return 0
                                                                                var h = wordCard.wordData.hex
                                                                                return parseInt(h.substring(2), 16) || 0
                                                                            }
                                                                            text: {
                                                                                var v = wv
                                                                                var s = ""
                                                                                for (var b = 15; b >= 0; b--) {
                                                                                    s += (v >> b) & 1 ? "1" : "0"
                                                                                    if (b > 0 && b % 4 === 0) s += " "
                                                                                }
                                                                                return s
                                                                            }
                                                                            color: (colors.textSecondary || "#94a3b8") + "B0"
                                                                            font.pixelSize: 11; font.family: "Consolas"
                                                                        }
                                                                    }

                                                                    // Segmented register bar (16 bits wide)
                                                                    Item {
                                                                        width: parent.width; height: 38

                                                                        // Build segments from fields
                                                                        Repeater {
                                                                            model: wordCard.wordFields

                                                                            Rectangle {
                                                                                required property var modelData
                                                                                required property int index
                                                                                property real unitW: (parent.width - 4) / 16
                                                                                x: 2 + modelData.localStart * unitW
                                                                                width: (modelData.localEnd - modelData.localStart) * unitW
                                                                                height: 22; y: 1; radius: 3
                                                                                color: modelData.suppressed ? "#6b728040"
                                                                                     : modelData.isActive ? modelData.color + "A0"
                                                                                     : modelData.color + "50"
                                                                                border.color: modelData.isActive && !modelData.suppressed ? modelData.color : "transparent"
                                                                                border.width: modelData.isActive && !modelData.suppressed ? 1.5 : 0

                                                                                Text {
                                                                                    anchors.centerIn: parent
                                                                                    text: {
                                                                                        var span = modelData.localEnd - modelData.localStart
                                                                                        if (span <= 1) return ""
                                                                                        var n = modelData.name
                                                                                        var maxChars = Math.floor(span * parent.unitW / 6.5)
                                                                                        return n.length > maxChars ? n.substring(0, maxChars - 1) + "\u2026" : n
                                                                                    }
                                                                                    color: modelData.suppressed ? "#6b7280" : "#f0f0f0"
                                                                                    font.pixelSize: 9; font.family: "Consolas"
                                                                                    font.bold: modelData.isActive
                                                                                }
                                                                            }
                                                                        }

                                                                        // Bit index ruler
                                                                        Row {
                                                                            anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.leftMargin: 2
                                                                            Repeater {
                                                                                model: 16
                                                                                Text {
                                                                                    required property int index
                                                                                    width: (parent.parent.width - 4) / 16
                                                                                    text: index.toString()
                                                                                    color: (colors.textSecondary || "#94a3b8") + "80"
                                                                                    font.pixelSize: 9; font.family: "Consolas"
                                                                                    horizontalAlignment: Text.AlignHCenter
                                                                                }
                                                                            }
                                                                        }
                                                                    }

                                                                    // Field rows for this word
                                                                    Repeater {
                                                                        model: wordCard.wordFields

                                                                        Row {
                                                                            required property var modelData
                                                                            required property int index
                                                                            spacing: 8
                                                                            height: 20

                                                                            // Color swatch
                                                                            Rectangle {
                                                                                width: 10; height: 10; radius: 3
                                                                                color: modelData.suppressed ? "#6b7280" : modelData.color
                                                                                opacity: modelData.isActive ? 1.0 : 0.6
                                                                                anchors.verticalCenter: parent.verticalCenter
                                                                            }

                                                                            // Bit range
                                                                            Text {
                                                                                text: "[" + modelData.localStart + ":" + (modelData.localEnd - 1) + "]"
                                                                                color: (colors.textSecondary || "#94a3b8") + "A0"
                                                                                font.pixelSize: 10; font.family: "Consolas"
                                                                                width: 42
                                                                                anchors.verticalCenter: parent.verticalCenter
                                                                            }

                                                                            // Field name
                                                                            Text {
                                                                                text: modelData.name
                                                                                color: modelData.isActive ? (colors.text || "#e2e8f0")
                                                                                     : (colors.textSecondary || "#94a3b8") + "C0"
                                                                                font.pixelSize: 11; font.family: "Consolas"
                                                                                font.bold: modelData.isActive
                                                                                width: 200; elide: Text.ElideRight
                                                                                anchors.verticalCenter: parent.verticalCenter
                                                                            }

                                                                            // Decoded value
                                                                            Text {
                                                                                text: modelData.decoded
                                                                                color: modelData.suppressed ? "#6b7280"
                                                                                     : modelData.type === "flag" && modelData.decoded === "YES" ? "#ef4444"
                                                                                     : modelData.type === "flag" ? "#10b981"
                                                                                     : modelData.type === "enum" ? "#c084fc"
                                                                                     : "#22d3ee"
                                                                                font.pixelSize: 11; font.family: "Consolas"; font.bold: true
                                                                                font.italic: modelData.suppressed || false
                                                                                anchors.verticalCenter: parent.verticalCenter
                                                                            }

                                                                            // Raw hex
                                                                            Text {
                                                                                text: modelData.raw_hex
                                                                                color: (colors.textSecondary || "#94a3b8") + "80"
                                                                                font.pixelSize: 10; font.family: "Consolas"
                                                                                anchors.verticalCenter: parent.verticalCenter
                                                                            }

                                                                            // Suppressed indicator
                                                                            Text {
                                                                                visible: modelData.suppressed
                                                                                text: "\u26a0 init"
                                                                                color: "#f59e0b"
                                                                                font.pixelSize: 9; font.italic: true; font.family: "Consolas"
                                                                                anchors.verticalCenter: parent.verticalCenter
                                                                            }
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Item { height: 8 }
                            }
                        }

                        // ── Fixed bottom navigator bar ──
                        Rectangle {
                            Layout.fillWidth: true
                            height: hkNavBottomContent.implicitHeight + 12
                            color: colors.surface || "#282840"
                            border.color: (colors.accent || "#06b6d4") + "30"
                            border.width: 1
                            visible: panel.hkCount > 0

                            ColumnLayout {
                                id: hkNavBottomContent
                                anchors.fill: parent; anchors.margins: 6
                                spacing: 4

                                // Info row: record badge + position
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 6
                                    Image {
                                        source: iconSource("fa5s.satellite-dish", colors.accent || "#06b6d4", 12)
                                        sourceSize: Qt.size(12, 12); smooth: true
                                    }
                                    Text {
                                        text: tr("decoded_telemetry")
                                        color: colors.text || "#e2e8f0"
                                        font.pixelSize: 11; font.bold: true
                                    }
                                    Item { Layout.fillWidth: true }
                                    Rectangle {
                                        width: recBadgeText.implicitWidth + 12; height: 20; radius: 6
                                        color: (colors.accent || "#06b6d4") + "20"
                                        visible: panel.hkSnapshot !== null
                                        Text {
                                            id: recBadgeText; anchors.centerIn: parent
                                            text: panel.hkSnapshot ? ("#" + panel.hkSnapshot.record + "  " + panel.hkSnapshot.time_str) : ""
                                            color: colors.accent || "#06b6d4"
                                            font.pixelSize: 10; font.family: "Consolas"; font.bold: true
                                        }
                                    }
                                }

                                // Navigation bar: |< < slider > >| position
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 4

                                    Rectangle {
                                        width: 26; height: 26; radius: 6
                                        color: hkFirstMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                        Image {
                                            anchors.centerIn: parent
                                            source: iconSource("fa5s.step-backward", panel.hkIndex > 0 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 11)
                                            sourceSize: Qt.size(11, 11); smooth: true
                                        }
                                        MouseArea {
                                            id: hkFirstMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { if (panel.hkIndex > 0) { panel.hkIndex = 0; hkSlider.value = 0; panel.loadHKSnapshot(0) } }
                                        }
                                    }
                                    Rectangle {
                                        width: 26; height: 26; radius: 6
                                        color: hkPrevMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                        Image {
                                            anchors.centerIn: parent
                                            source: iconSource("fa5s.chevron-left", panel.hkIndex > 0 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 11)
                                            sourceSize: Qt.size(11, 11); smooth: true
                                        }
                                        MouseArea {
                                            id: hkPrevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (panel.hkIndex > 0) {
                                                    panel.hkIndex--
                                                    hkSlider.value = panel.hkIndex
                                                    panel.loadHKSnapshot(panel.hkIndex)
                                                }
                                            }
                                        }
                                    }

                                    Slider {
                                        id: hkSlider
                                        Layout.fillWidth: true
                                        from: 0; to: Math.max(panel.hkCount - 1, 0)
                                        stepSize: 1; value: panel.hkIndex
                                        snapMode: Slider.SnapAlways

                                        background: Rectangle {
                                            x: hkSlider.leftPadding
                                            y: hkSlider.topPadding + hkSlider.availableHeight / 2 - height / 2
                                            width: hkSlider.availableWidth; height: 4; radius: 2
                                            color: colors.border || "#334155"
                                            Rectangle {
                                                width: hkSlider.visualPosition * parent.width; height: parent.height; radius: 2
                                                color: colors.accent || "#06b6d4"
                                            }
                                        }
                                        handle: Rectangle {
                                            x: hkSlider.leftPadding + hkSlider.visualPosition * (hkSlider.availableWidth - width)
                                            y: hkSlider.topPadding + hkSlider.availableHeight / 2 - height / 2
                                            width: 14; height: 14; radius: 7
                                            color: hkSlider.pressed ? Qt.lighter(colors.accent || "#06b6d4", 1.2) : (colors.accent || "#06b6d4")
                                            border.color: colors.background || "#1e1e2e"; border.width: 2
                                        }

                                        onMoved: {
                                            var idx = Math.round(value)
                                            if (idx !== panel.hkIndex) {
                                                panel.hkIndex = idx
                                                panel.loadHKSnapshot(idx)
                                            }
                                        }
                                    }

                                    Rectangle {
                                        width: 26; height: 26; radius: 6
                                        color: hkNextMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                        Image {
                                            anchors.centerIn: parent
                                            source: iconSource("fa5s.chevron-right", panel.hkIndex < panel.hkCount - 1 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 11)
                                            sourceSize: Qt.size(11, 11); smooth: true
                                        }
                                        MouseArea {
                                            id: hkNextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (panel.hkIndex < panel.hkCount - 1) {
                                                    panel.hkIndex++
                                                    hkSlider.value = panel.hkIndex
                                                    panel.loadHKSnapshot(panel.hkIndex)
                                                }
                                            }
                                        }
                                    }
                                    Rectangle {
                                        width: 26; height: 26; radius: 6
                                        color: hkLastMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                        Image {
                                            anchors.centerIn: parent
                                            source: iconSource("fa5s.step-forward", panel.hkIndex < panel.hkCount - 1 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 11)
                                            sourceSize: Qt.size(11, 11); smooth: true
                                        }
                                        MouseArea {
                                            id: hkLastMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var last = panel.hkCount - 1
                                                if (panel.hkIndex < last) {
                                                    panel.hkIndex = last
                                                    hkSlider.value = last
                                                    panel.loadHKSnapshot(last)
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        text: (panel.hkIndex + 1) + " / " + panel.hkCount
                                        color: colors.textSecondary || "#94a3b8"
                                        font.pixelSize: 10; font.family: "Consolas"
                                        Layout.preferredWidth: 70
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }
                            }
                        }
                        } // end TAB 0 wrapper ColumnLayout

                        // ── TAB 1: Raw Log Viewer ──
                        Item {
                            id: rawLogViewer
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: bus1553Container.currentTab === 1

                            property int targetLine: bus1553Container.rawLogTargetLine
                            property var rawSearchResults: []
                            property int rawSearchIdx: -1
                            property var bookmarkedLines: ({})   // line_no → true
                            property var rawLogStats: ({})
                            property bool filterHK: true
                            property bool filterCMD: true
                            property bool filterFB: true
                            property bool filterSync: true
                            property bool filterOther: true
                            property bool hasActiveFilter: !filterHK || !filterCMD || !filterFB || !filterSync || !filterOther
                            property bool rawSearchRegex: false
                            property bool rawWordWrap: false
                            property string filterJson: JSON.stringify({hk: filterHK, cmd: filterCMD, fb: filterFB, sync: filterSync, other: filterOther})
                            property int filteredTotal: 0

                            onFilterJsonChanged: updateFilteredTotal()

                            function updateFilteredTotal() {
                                if (bus1553Container.rawLogTotalLines > 0) {
                                    filteredTotal = graphManager.getFilteredRawLogTotal(panel.graphId, filterJson);
                                } else {
                                    filteredTotal = 0;
                                }
                            }

                            function scrollToRealLine(realLine) {
                                var filtIdx = graphManager.getFilteredIndexOf(panel.graphId, filterJson, realLine);
                                if (filtIdx >= 0) {
                                    rawLogListView.positionViewAtIndex(Math.max(0, filtIdx - 2), ListView.Beginning);
                                }
                                bus1553Container.rawLogTargetLine = realLine;
                            }

                            function loadStats() {
                                rawLogStats = graphManager.getRawLogStats(panel.graphId);
                            }
                            Component.onCompleted: { loadStats(); updateFilteredTotal(); }

                            Connections {
                                target: bus1553Container
                                function onRawLogTotalLinesChanged() { rawLogViewer.updateFilteredTotal(); }
                            }

                            function syncToHK() {
                                if (panel.hkIndex >= 0 && panel.hkCount > 0) {
                                    var ctx = graphManager.getRawLogContext(panel.graphId, panel.hkIndex)
                                    bus1553Container.rawLogTotalLines = ctx.total_lines
                                    updateFilteredTotal();
                                    scrollToRealLine(ctx.record_line);
                                }
                            }

                            onTargetLineChanged: {
                                if (visible) {
                                    scrollToRealLine(targetLine);
                                }
                            }

                            // Header bar with line info and search
                            Rectangle {
                                id: rawLogHeader
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                height: 36; radius: 4
                                color: colors.surface || "#282840"

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                    spacing: 6

                                    Image {
                                        source: iconSource("fa5s.file-code", colors.accent || "#06b6d4", 13)
                                        sourceSize: Qt.size(13, 13); smooth: true
                                    }
                                    Text {
                                        text: tr("tab_raw_log")
                                        color: colors.text || "#e2e8f0"
                                        font.pixelSize: 13; font.bold: true
                                    }

                                    // ── Search / Go-to field ──
                                    Rectangle {
                                        Layout.preferredWidth: 220; height: 26; radius: 4
                                        color: (colors.background || "#1e1b2e") + "B0"
                                        border.color: rawSearchField.activeFocus ? (colors.accent || "#06b6d4") : (colors.border || "#334155")
                                        border.width: 1

                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 4
                                            spacing: 4
                                            Image {
                                                source: iconSource("fa5s.search", colors.textSecondary || "#94a3b8", 11)
                                                sourceSize: Qt.size(11, 11); smooth: true
                                            }
                                            TextInput {
                                                id: rawSearchField
                                                Layout.fillWidth: true
                                                color: colors.text || "#e2e8f0"
                                                font.pixelSize: 11; font.family: "Consolas"
                                                clip: true
                                                selectByMouse: true
                                                property string placeholder: tr("raw_search_placeholder") || "Search / Go to line..."
                                                Text {
                                                    anchors.fill: parent; anchors.verticalCenter: parent.verticalCenter
                                                    text: rawSearchField.placeholder
                                                    color: (colors.textSecondary || "#94a3b8") + "80"
                                                    font: rawSearchField.font
                                                    visible: !rawSearchField.text && !rawSearchField.activeFocus
                                                }
                                                onAccepted: {
                                                    var q = text.trim();
                                                    if (!q) return;
                                                    // Try as line number first
                                                    var num = parseInt(q);
                                                    if (!isNaN(num) && num > 0 && num <= bus1553Container.rawLogTotalLines) {
                                                        rawLogViewer.scrollToRealLine(num - 1);
                                                        rawLogViewer.rawSearchResults = [];
                                                        rawLogViewer.rawSearchIdx = -1;
                                                        return;
                                                    }
                                                    // Text search
                                                    rawLogViewer.rawSearchResults = graphManager.findRawLogLines(panel.graphId, q, rawLogViewer.rawSearchRegex);
                                                    rawLogViewer.rawSearchIdx = rawLogViewer.rawSearchResults.length > 0 ? 0 : -1;
                                                    if (rawLogViewer.rawSearchIdx >= 0) {
                                                        var ln = rawLogViewer.rawSearchResults[0].line_no;
                                                        rawLogViewer.scrollToRealLine(ln);
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // ── Regex toggle ──
                                    Rectangle {
                                        width: 26; height: 22; radius: 4
                                        color: rawLogViewer.rawSearchRegex
                                            ? (colors.accent || "#06b6d4") + "40"
                                            : regexToggleMA.containsMouse ? (colors.accent || "#06b6d4") + "18" : "transparent"
                                        border.color: rawLogViewer.rawSearchRegex ? (colors.accent || "#06b6d4") : "transparent"
                                        border.width: 1
                                        Text {
                                            anchors.centerIn: parent
                                            text: ".*"
                                            color: rawLogViewer.rawSearchRegex ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
                                            font.pixelSize: 11; font.family: "Consolas"; font.bold: true
                                        }
                                        MouseArea {
                                            id: regexToggleMA; anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: rawLogViewer.rawSearchRegex = !rawLogViewer.rawSearchRegex
                                        }
                                        ToolTip {
                                            visible: regexToggleMA.containsMouse
                                            text: rawLogViewer.rawSearchRegex ? "Regex activado" : "Activar búsqueda regex"
                                            delay: 400
                                        }
                                    }

                                    // Search result navigation
                                    Text {
                                        visible: rawLogViewer.rawSearchResults.length > 0
                                        text: (rawLogViewer.rawSearchIdx + 1) + "/" + rawLogViewer.rawSearchResults.length
                                        color: colors.accent || "#06b6d4"
                                        font.pixelSize: 10; font.family: "Consolas"
                                    }
                                    // Next match
                                    Rectangle {
                                        visible: rawLogViewer.rawSearchResults.length > 1
                                        width: 22; height: 22; radius: 4
                                        color: rawNextMA.containsMouse ? (colors.accent || "#06b6d4") + "30" : "transparent"
                                        Text { anchors.centerIn: parent; text: "▼"; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 10 }
                                        MouseArea {
                                            id: rawNextMA; anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (rawLogViewer.rawSearchResults.length === 0) return;
                                                rawLogViewer.rawSearchIdx = (rawLogViewer.rawSearchIdx + 1) % rawLogViewer.rawSearchResults.length;
                                                var ln = rawLogViewer.rawSearchResults[rawLogViewer.rawSearchIdx].line_no;
                                                rawLogViewer.scrollToRealLine(ln);
                                            }
                                        }
                                    }
                                    // Prev match
                                    Rectangle {
                                        visible: rawLogViewer.rawSearchResults.length > 1
                                        width: 22; height: 22; radius: 4
                                        color: rawPrevMA.containsMouse ? (colors.accent || "#06b6d4") + "30" : "transparent"
                                        Text { anchors.centerIn: parent; text: "▲"; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 10 }
                                        MouseArea {
                                            id: rawPrevMA; anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (rawLogViewer.rawSearchResults.length === 0) return;
                                                rawLogViewer.rawSearchIdx = (rawLogViewer.rawSearchIdx - 1 + rawLogViewer.rawSearchResults.length) % rawLogViewer.rawSearchResults.length;
                                                var ln = rawLogViewer.rawSearchResults[rawLogViewer.rawSearchIdx].line_no;
                                                rawLogViewer.scrollToRealLine(ln);
                                            }
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    Text {
                                        text: tr("raw_line") + " " + (bus1553Container.rawLogTargetLine + 1) + " / " + bus1553Container.rawLogTotalLines +
                                              (rawLogViewer.hasActiveFilter ? ("  (" + rawLogViewer.filteredTotal + " visible)") : "")
                                        color: colors.textSecondary || "#94a3b8"
                                        font.pixelSize: 11; font.family: "Consolas"
                                    }
                                    // Record badge
                                    Rectangle {
                                        visible: panel.hkSnapshot !== null
                                        width: rawRecBadge.implicitWidth + 14; height: 22; radius: 6
                                        color: (colors.accent || "#06b6d4") + "20"
                                        Text {
                                            id: rawRecBadge; anchors.centerIn: parent
                                            text: panel.hkSnapshot ? ("HK #" + panel.hkSnapshot.record + "  " + panel.hkSnapshot.time_str) : ""
                                            color: colors.accent || "#06b6d4"
                                            font.pixelSize: 11; font.family: "Consolas"; font.bold: true
                                        }
                                    }
                                }
                            }
                            // ── Toolbar: Filters + Error Nav + Bookmarks ──
                            Rectangle {
                                id: rawLogToolbar
                                anchors.left: parent.left; anchors.right: parent.right
                                anchors.top: rawLogHeader.bottom; anchors.topMargin: 2
                                height: 30; radius: 4
                                color: (colors.surface || "#282840") + "80"

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                    spacing: 4

                                    // ── Filter chips ──
                                    Repeater {
                                        model: [
                                            { key: "hk",   label: "HK",   col: "#06b6d4" },
                                            { key: "cmd",  label: "CMD",  col: "#f59e0b" },
                                            { key: "fb",   label: "FB",   col: "#8b5cf6" },
                                            { key: "sync", label: "SYNC", col: "#10b981" },
                                            { key: "other",label: "OTHER",col: "#94a3b8" }
                                        ]

                                        Rectangle {
                                            required property var modelData
                                            required property int index
                                            property bool active: {
                                                switch(modelData.key) {
                                                    case "hk": return rawLogViewer.filterHK;
                                                    case "cmd": return rawLogViewer.filterCMD;
                                                    case "fb": return rawLogViewer.filterFB;
                                                    case "sync": return rawLogViewer.filterSync;
                                                    case "other": return rawLogViewer.filterOther;
                                                    default: return true;
                                                }
                                            }
                                            width: chipLabel.implicitWidth + countLabel.implicitWidth + 18; height: 22; radius: 4
                                            color: active ? modelData.col + "30" : (colors.surface || "#282840")
                                            border.color: active ? modelData.col + "60" : (colors.border || "#334155") + "40"
                                            border.width: 1

                                            Row {
                                                anchors.centerIn: parent; spacing: 4
                                                Text {
                                                    id: chipLabel
                                                    text: modelData.label
                                                    color: active ? modelData.col : (colors.textSecondary || "#94a3b8") + "60"
                                                    font.pixelSize: 9; font.bold: true; font.family: "Consolas"
                                                }
                                                Text {
                                                    id: countLabel
                                                    text: rawLogViewer.rawLogStats[modelData.key] !== undefined
                                                        ? rawLogViewer.rawLogStats[modelData.key].toString() : "0"
                                                    color: active ? modelData.col + "B0" : (colors.textSecondary || "#94a3b8") + "40"
                                                    font.pixelSize: 8; font.family: "Consolas"
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    switch(modelData.key) {
                                                        case "hk": rawLogViewer.filterHK = !rawLogViewer.filterHK; break;
                                                        case "cmd": rawLogViewer.filterCMD = !rawLogViewer.filterCMD; break;
                                                        case "fb": rawLogViewer.filterFB = !rawLogViewer.filterFB; break;
                                                        case "sync": rawLogViewer.filterSync = !rawLogViewer.filterSync; break;
                                                        case "other": rawLogViewer.filterOther = !rawLogViewer.filterOther; break;
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Separator
                                    Rectangle { width: 1; height: 18; color: (colors.border || "#334155") + "40"; Layout.alignment: Qt.AlignVCenter }

                                    // ── Error navigation ──
                                    Rectangle {
                                        width: errNavRow.implicitWidth + 12; height: 22; radius: 4
                                        color: (rawLogViewer.rawLogStats.errors || 0) > 0 ? "#ef444420" : "transparent"
                                        border.color: (rawLogViewer.rawLogStats.errors || 0) > 0 ? "#ef444440" : (colors.border || "#334155") + "30"
                                        border.width: 1
                                        visible: true

                                        Row {
                                            id: errNavRow; anchors.centerIn: parent; spacing: 3
                                            Text {
                                                text: "◀"; color: "#f87171"; font.pixelSize: 9
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        var ln = graphManager.nextErrorLine(panel.graphId, bus1553Container.rawLogTargetLine, false);
                                                        if (ln >= 0) rawLogViewer.scrollToRealLine(ln);
                                                    }
                                                }
                                            }
                                            Text {
                                                text: "ERR " + (rawLogViewer.rawLogStats.errors || 0)
                                                color: (rawLogViewer.rawLogStats.errors || 0) > 0 ? "#f87171" : (colors.textSecondary || "#94a3b8") + "60"
                                                font.pixelSize: 9; font.bold: true; font.family: "Consolas"
                                            }
                                            Text {
                                                text: "▶"; color: "#f87171"; font.pixelSize: 9
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        var ln = graphManager.nextErrorLine(panel.graphId, bus1553Container.rawLogTargetLine, true);
                                                        if (ln >= 0) rawLogViewer.scrollToRealLine(ln);
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // ── Warning navigation ──
                                    Rectangle {
                                        width: warnNavRow.implicitWidth + 12; height: 22; radius: 4
                                        color: (rawLogViewer.rawLogStats.warnings || 0) > 0 ? "#f59e0b20" : "transparent"
                                        border.color: (rawLogViewer.rawLogStats.warnings || 0) > 0 ? "#f59e0b40" : (colors.border || "#334155") + "30"
                                        border.width: 1

                                        Row {
                                            id: warnNavRow; anchors.centerIn: parent; spacing: 3
                                            Text {
                                                text: "◀"; color: "#fbbf24"; font.pixelSize: 9
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        var ln = graphManager.nextWarnLine(panel.graphId, bus1553Container.rawLogTargetLine, false);
                                                        if (ln >= 0) rawLogViewer.scrollToRealLine(ln);
                                                    }
                                                }
                                            }
                                            Text {
                                                text: "WARN " + (rawLogViewer.rawLogStats.warnings || 0)
                                                color: (rawLogViewer.rawLogStats.warnings || 0) > 0 ? "#fbbf24" : (colors.textSecondary || "#94a3b8") + "60"
                                                font.pixelSize: 9; font.bold: true; font.family: "Consolas"
                                            }
                                            Text {
                                                text: "▶"; color: "#fbbf24"; font.pixelSize: 9
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        var ln = graphManager.nextWarnLine(panel.graphId, bus1553Container.rawLogTargetLine, true);
                                                        if (ln >= 0) rawLogViewer.scrollToRealLine(ln);
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Separator
                                    Rectangle { width: 1; height: 18; color: (colors.border || "#334155") + "40"; Layout.alignment: Qt.AlignVCenter }

                                    // ── Bookmark navigation ──
                                    Rectangle {
                                        width: bmNavRow.implicitWidth + 12; height: 22; radius: 4
                                        color: Object.keys(rawLogViewer.bookmarkedLines).length > 0 ? "#60a5fa20" : "transparent"
                                        border.color: Object.keys(rawLogViewer.bookmarkedLines).length > 0 ? "#60a5fa40" : (colors.border || "#334155") + "30"
                                        border.width: 1

                                        Row {
                                            id: bmNavRow; anchors.centerIn: parent; spacing: 3
                                            Text {
                                                text: "◀"; color: "#60a5fa"; font.pixelSize: 9
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        var ln = graphManager.nextBookmark(panel.graphId, bus1553Container.rawLogTargetLine, false);
                                                        if (ln >= 0) rawLogViewer.scrollToRealLine(ln);
                                                    }
                                                }
                                            }
                                            Text {
                                                text: "🔖 " + Object.keys(rawLogViewer.bookmarkedLines).length
                                                color: Object.keys(rawLogViewer.bookmarkedLines).length > 0 ? "#60a5fa" : (colors.textSecondary || "#94a3b8") + "60"
                                                font.pixelSize: 9; font.bold: true; font.family: "Consolas"
                                            }
                                            Text {
                                                text: "▶"; color: "#60a5fa"; font.pixelSize: 9
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        var ln = graphManager.nextBookmark(panel.graphId, bus1553Container.rawLogTargetLine, true);
                                                        if (ln >= 0) rawLogViewer.scrollToRealLine(ln);
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    // ── Help button ──
                                    // ── Word-wrap toggle ──
                                    Rectangle {
                                        width: 26; height: 22; radius: 4
                                        color: rawLogViewer.rawWordWrap
                                            ? (colors.accent || "#06b6d4") + "40"
                                            : wrapToggleMA.containsMouse ? (colors.accent || "#06b6d4") + "18" : "transparent"
                                        border.color: rawLogViewer.rawWordWrap ? (colors.accent || "#06b6d4") : "transparent"
                                        border.width: 1
                                        Layout.alignment: Qt.AlignVCenter
                                        Text {
                                            anchors.centerIn: parent
                                            text: "↩"
                                            color: rawLogViewer.rawWordWrap ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
                                            font.pixelSize: 12; font.bold: true
                                        }
                                        MouseArea {
                                            id: wrapToggleMA; anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: rawLogViewer.rawWordWrap = !rawLogViewer.rawWordWrap
                                        }
                                        ToolTip {
                                            visible: wrapToggleMA.containsMouse
                                            text: rawLogViewer.rawWordWrap ? "Word wrap activado" : "Activar word wrap"
                                            delay: 400
                                        }
                                    }

                                    Rectangle {
                                        id: toolbarHelpBtn
                                        width: 20; height: 20; radius: 10
                                        color: toolbarHelpMa.containsMouse ? "#60a5fa30" : "transparent"
                                        border.color: "#60a5fa60"; border.width: 1
                                        Layout.alignment: Qt.AlignVCenter

                                        Text {
                                            anchors.centerIn: parent
                                            text: "?"
                                            color: "#60a5fa"; font.pixelSize: 11; font.bold: true; font.family: "Consolas"
                                        }
                                        MouseArea {
                                            id: toolbarHelpMa
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                                            onClicked: toolbarHelpPopup.visible = !toolbarHelpPopup.visible
                                        }
                                    }
                                }

                                // ── Help popup (reparented to rawLogViewer for z-order) ──
                                Rectangle {
                                    id: toolbarHelpPopup
                                    parent: rawLogViewer
                                    visible: false
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    y: rawLogToolbar.y + rawLogToolbar.height + 4
                                    width: 420; radius: 8; z: 200
                                    height: helpCol.implicitHeight + 20
                                    color: "#020617"; border.color: "#475569"; border.width: 2

                                    // Close on click outside
                                    MouseArea {
                                        parent: rawLogViewer
                                        anchors.fill: parent; z: 199
                                        visible: toolbarHelpPopup.visible
                                        onClicked: toolbarHelpPopup.visible = false
                                    }

                                    Column {
                                        id: helpCol
                                        anchors.fill: parent; anchors.margins: 10; spacing: 8

                                        Text {
                                            text: "Barra de filtros del visor de datos crudos"
                                            color: "#facc15"; font.pixelSize: 11; font.bold: true; font.family: "Consolas"
                                        }
                                        Rectangle { width: parent.width; height: 1; color: "#33415540" }

                                        // Filter chips
                                        Row {
                                            spacing: 6
                                            Rectangle { width: 10; height: 10; radius: 3; color: "#06b6d4"; anchors.verticalCenter: parent.verticalCenter }
                                            Text {
                                                width: 390
                                                text: "<b style='color:#06b6d4'>HK</b> · <b style='color:#f59e0b'>CMD</b> · <b style='color:#8b5cf6'>FB</b> · <b style='color:#10b981'>SYNC</b> · <b style='color:#94a3b8'>OTHER</b><br/>" +
                                                      "<font color='#94a3b8'>Filtros por tipo de mensaje MIL-STD-1553. Haz clic para mostrar/ocultar cada tipo. " +
                                                      "El número indica cuántos mensajes hay de ese tipo.</font>"
                                                color: "#e2e8f0"; font.pixelSize: 9; font.family: "Consolas"
                                                textFormat: Text.RichText; wrapMode: Text.WordWrap
                                            }
                                        }

                                        Row {
                                            spacing: 6
                                            Rectangle { width: 10; height: 10; radius: 3; color: "#06b6d4"; anchors.verticalCenter: parent.verticalCenter }
                                            Text {
                                                width: 390
                                                text: "<b style='color:#e2e8f0'>HK</b> = Housekeeping (SA3 T) — Telemetría periódica del BMS<br/>" +
                                                      "<b style='color:#e2e8f0'>CMD</b> = Command (SA15-26 R) — Comandos enviados al BMS<br/>" +
                                                      "<b style='color:#e2e8f0'>FB</b> = Feedback (SA15-26 T) — Respuestas del BMS (incluye celdas)<br/>" +
                                                      "<b style='color:#e2e8f0'>SYNC</b> = Sincronización del bus<br/>" +
                                                      "<b style='color:#e2e8f0'>OTHER</b> = Otros mensajes no clasificados"
                                                color: "#94a3b8"; font.pixelSize: 9; font.family: "Consolas"
                                                textFormat: Text.RichText; wrapMode: Text.WordWrap
                                            }
                                        }

                                        Rectangle { width: parent.width; height: 1; color: "#33415540" }

                                        // Error / Warn nav
                                        Row {
                                            spacing: 6
                                            Rectangle { width: 10; height: 10; radius: 3; color: "#ef4444"; anchors.verticalCenter: parent.verticalCenter }
                                            Text {
                                                width: 390
                                                text: "<b style='color:#f87171'>ERR</b> / <b style='color:#fbbf24'>WARN</b><br/>" +
                                                      "<font color='#94a3b8'>Navegación rápida entre mensajes con errores o advertencias del bus. " +
                                                      "Usa ◀ ▶ para saltar al error/warning anterior o siguiente.</font>"
                                                color: "#e2e8f0"; font.pixelSize: 9; font.family: "Consolas"
                                                textFormat: Text.RichText; wrapMode: Text.WordWrap
                                            }
                                        }

                                        // Bookmarks
                                        Row {
                                            spacing: 6
                                            Rectangle { width: 10; height: 10; radius: 3; color: "#60a5fa"; anchors.verticalCenter: parent.verticalCenter }
                                            Text {
                                                width: 390
                                                text: "<b style='color:#60a5fa'>🔖 Marcadores</b><br/>" +
                                                      "<font color='#94a3b8'>Haz clic en el número de línea para marcar/desmarcar. " +
                                                      "Usa ◀ ▶ para navegar entre líneas marcadas.</font>"
                                                color: "#e2e8f0"; font.pixelSize: 9; font.family: "Consolas"
                                                textFormat: Text.RichText; wrapMode: Text.WordWrap
                                            }
                                        }

                                        Rectangle { width: parent.width; height: 1; color: "#33415540" }

                                        // Expand hint
                                        Text {
                                            width: parent.width
                                            text: "<font color='#94a3b8'>▸ Haz clic en un mensaje para expandir y ver los campos ICD decodificados, " +
                                                  "los valores hexadecimales y las unidades de ingeniería.</font>"
                                            font.pixelSize: 9; font.family: "Consolas"
                                            textFormat: Text.RichText; wrapMode: Text.WordWrap
                                        }
                                    }
                                }
                            }

                            // Raw log body
                            ListView {
                                id: rawLogListView
                                anchors.left: parent.left; anchors.right: parent.right
                                anchors.top: rawLogToolbar.bottom; anchors.topMargin: 2
                                anchors.bottom: parent.bottom
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                model: rawLogViewer.filteredTotal
                                cacheBuffer: 2000

                                delegate: Rectangle {
                                    id: rawLineDelegate
                                    required property int index
                                    width: rawLogListView.width
                                    height: rawDecodeLoader.active ? (rawLineRow.implicitHeight + rawDecodeLoader.height) : rawLineRow.implicitHeight

                                    // Lazy-load line data (now from filtered page)
                                    property var lineData: null
                                    property int realLineNo: lineData ? lineData.line_no : -1
                                    property bool isTarget: realLineNo >= 0 && realLineNo === bus1553Container.rawLogTargetLine
                                    property bool isHK: lineData ? lineData.is_hk : false
                                    property bool isRecStart: lineData ? lineData.is_record_start : false
                                    property bool hasError: lineData ? lineData.has_error : false
                                    property bool hasWarn: lineData ? lineData.has_warn : false
                                    property string lineType: lineData ? lineData.type : ""
                                    property string msgType: lineData ? lineData.msg_type : ""
                                    property bool expanded: false
                                    property bool isBookmarked: realLineNo >= 0 && rawLogViewer.bookmarkedLines[realLineNo] === true

                                    // Syntax color by line type
                                    function syntaxColor() {
                                        if (isTarget) return colors.text || "#e2e8f0";
                                        switch (lineType) {
                                            case "record":    return "#60a5fa";  // blue
                                            case "timestamp": return "#4ade80";  // green
                                            case "delta":     return "#86efac";  // light green
                                            case "msg":       return "#c084fc";  // purple
                                            case "bus":       return hasError ? "#f87171" : hasWarn ? "#fbbf24" : (colors.textSecondary || "#94a3b8");
                                            case "cw":        return "#fbbf24";  // amber
                                            case "data":      return "#22d3ee";  // cyan
                                            case "header":    return colors.textSecondary || "#94a3b8";
                                            case "separator": return (colors.textSecondary || "#94a3b8") + "50";
                                            default:          return colors.textSecondary || "#94a3b8";
                                        }
                                    }

                                    // Message type badge color
                                    function msgBadgeColor() {
                                        switch (msgType) {
                                            case "hk":   return "#06b6d4";
                                            case "cmd":  return "#f59e0b";
                                            case "fb":   return "#8b5cf6";
                                            case "sync": return "#10b981";
                                            default:     return "";
                                        }
                                    }

                                    color: isTarget ? (colors.accent || "#06b6d4") + "30"
                                         : isBookmarked ? "#60a5fa18"
                                         : hasError && isRecStart ? "#ef444418"
                                         : hasWarn && isRecStart ? "#f59e0b10"
                                         : isHK && isRecStart ? (colors.accent || "#06b6d4") + "10"
                                         : isRecStart ? (colors.surface || "#282840") + "60"
                                         : "transparent"

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            bus1553Container.rawLogTargetLine = rawLineDelegate.realLineNo;
                                            // Toggle decode panel if it's a record start line
                                            if (rawLineDelegate.isRecStart) {
                                                rawLineDelegate.expanded = !rawLineDelegate.expanded;
                                            }
                                            var hkIdx = graphManager.getHKIndexFromRawLine(panel.graphId, rawLineDelegate.realLineNo);
                                            if (hkIdx >= 0) {
                                                panel.hkIndex = hkIdx;
                                                if (typeof panel.loadHKSnapshot === "function") {
                                                    panel.loadHKSnapshot(hkIdx);
                                                }
                                            }
                                        }
                                        onDoubleClicked: {
                                            // Toggle bookmark on double-click
                                            var rln = rawLineDelegate.realLineNo;
                                            var nowBM = graphManager.toggleBookmark(panel.graphId, rln);
                                            var copy = Object.assign({}, rawLogViewer.bookmarkedLines);
                                            if (nowBM) copy[rln] = true;
                                            else delete copy[rln];
                                            rawLogViewer.bookmarkedLines = copy;
                                        }
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    Component.onCompleted: {
                                        var lines = graphManager.getFilteredRawLogPage(panel.graphId, rawLogViewer.filterJson, index, 1)
                                        if (lines.length > 0) lineData = lines[0]
                                    }

                                    Column {
                                        anchors.left: parent.left; anchors.right: parent.right

                                        RowLayout {
                                            id: rawLineRow
                                            width: parent.width; implicitHeight: Math.max(20, rawLineText.implicitHeight + 4)
                                            anchors.leftMargin: 6; anchors.rightMargin: 6
                                            spacing: 6

                                            // Error/Warning left indicator
                                            Rectangle {
                                                width: 3; Layout.fillHeight: true
                                                Layout.topMargin: 2; Layout.bottomMargin: 2
                                                radius: 1
                                                color: rawLineDelegate.isTarget ? (colors.accent || "#06b6d4")
                                                     : rawLineDelegate.hasError ? "#ef4444"
                                                     : rawLineDelegate.hasWarn ? "#f59e0b"
                                                     : "transparent"
                                            }

                                            // Line number (real line number)
                                            Text {
                                                text: rawLineDelegate.realLineNo >= 0 ? (rawLineDelegate.realLineNo + 1).toString() : ""
                                                color: rawLineDelegate.isBookmarked ? "#60a5fa"
                                                     : rawLineDelegate.isTarget ? (colors.accent || "#06b6d4")
                                                     : (colors.textSecondary || "#94a3b8") + "80"
                                                font.pixelSize: 11; font.family: "Consolas"
                                                Layout.preferredWidth: 42
                                                horizontalAlignment: Text.AlignRight
                                            }

                                            // Bookmark indicator
                                            Text {
                                                text: rawLineDelegate.isBookmarked ? "🔖" : ""
                                                font.pixelSize: 8
                                                Layout.preferredWidth: 12
                                                Layout.alignment: Qt.AlignVCenter
                                            }

                                            // Separator
                                            Rectangle {
                                                width: 1; Layout.fillHeight: true
                                                Layout.topMargin: 3; Layout.bottomMargin: 3
                                                color: (colors.border || "#334155") + "60"
                                            }

                                            // Message type badge (only on record start lines)
                                            Rectangle {
                                                visible: rawLineDelegate.isRecStart && rawLineDelegate.msgBadgeColor() !== ""
                                                width: visible ? msgBadgeTxt.implicitWidth + 8 : 0; height: 14; radius: 3
                                                color: rawLineDelegate.msgBadgeColor() ? rawLineDelegate.msgBadgeColor() + "30" : "transparent"
                                                Text {
                                                    id: msgBadgeTxt; anchors.centerIn: parent
                                                    text: rawLineDelegate.msgType.toUpperCase()
                                                    color: rawLineDelegate.msgBadgeColor() || "#888"
                                                    font.pixelSize: 8; font.bold: true; font.family: "Consolas"
                                                }
                                            }

                                            // HK indicator dot (only for non-badge lines)
                                            Rectangle {
                                                visible: !rawLineDelegate.isRecStart && rawLineDelegate.isHK
                                                width: 6; height: 6; radius: 3
                                                color: colors.accent || "#06b6d4"
                                                Layout.alignment: Qt.AlignVCenter
                                            }

                                            // Expand indicator for record starts
                                            Text {
                                                visible: rawLineDelegate.isRecStart
                                                text: rawLineDelegate.expanded ? "▾" : "▸"
                                                color: (colors.textSecondary || "#94a3b8") + "80"
                                                font.pixelSize: 10
                                                Layout.preferredWidth: 12
                                            }

                                            // Line text with syntax color and search highlighting
                                            Text {
                                                id: rawLineText
                                                property string rawText: rawLineDelegate.lineData ? rawLineDelegate.lineData.text : ""
                                                property string highlightedText: {
                                                    if (!rawText) return "";
                                                    // Check if this line is a search match
                                                    var results = rawLogViewer.rawSearchResults;
                                                    if (results.length === 0) return "";
                                                    var rln = rawLineDelegate.realLineNo;
                                                    for (var i = 0; i < results.length; i++) {
                                                        if (results[i].line_no === rln) {
                                                            var ms = results[i].match_start;
                                                            var me = results[i].match_end;
                                                            var before = rawText.substring(0, ms).replace(/</g, "&lt;");
                                                            var match = rawText.substring(ms, me).replace(/</g, "&lt;");
                                                            var after = rawText.substring(me).replace(/</g, "&lt;");
                                                            var isActive = (rawLogViewer.rawSearchIdx === i);
                                                            var bg = isActive ? "#f59e0b" : "#f59e0b60";
                                                            var fg = isActive ? "#000" : "#fff";
                                                            return "<span style='color:" + rawLineDelegate.syntaxColor() + "'>" + before + "</span>" +
                                                                   "<span style='background-color:" + bg + ";color:" + fg + "'>" + match + "</span>" +
                                                                   "<span style='color:" + rawLineDelegate.syntaxColor() + "'>" + after + "</span>";
                                                        }
                                                    }
                                                    return "";
                                                }
                                                text: highlightedText || rawText
                                                textFormat: highlightedText ? Text.RichText : Text.PlainText
                                                color: rawLineDelegate.syntaxColor()
                                                font.pixelSize: 11; font.family: "Consolas"
                                                font.bold: rawLineDelegate.isRecStart
                                                Layout.fillWidth: true
                                                elide: rawLogViewer.rawWordWrap ? Text.ElideNone : Text.ElideRight
                                                wrapMode: rawLogViewer.rawWordWrap ? Text.WrapAnywhere : Text.NoWrap
                                            }
                                        }

                                        // ── Expandable ICD decode panel ──
                                        Loader {
                                            id: rawDecodeLoader
                                            active: rawLineDelegate.expanded && rawLineDelegate.isRecStart
                                            width: parent.width
                                            sourceComponent: Component {
                                                Rectangle {
                                                    id: decodePanel
                                                    width: parent ? parent.width : 0
                                                    height: decodePanelCol.implicitHeight + 12
                                                    color: (colors.surface || "#282840") + "C0"
                                                    radius: 4
                                                    border.color: (colors.border || "#334155") + "40"
                                                    border.width: 1

                                                    property var decodeData: null
                                                    Component.onCompleted: {
                                                        decodeData = graphManager.decodeRecordAtLine(panel.graphId, rawLineDelegate.realLineNo);
                                                    }

                                                    Column {
                                                        id: decodePanelCol
                                                        anchors.left: parent.left; anchors.right: parent.right
                                                        anchors.top: parent.top; anchors.margins: 6
                                                        spacing: 3

                                                        // Record header
                                                        RowLayout {
                                                            width: parent.width; spacing: 8
                                                            Text {
                                                                text: decodePanel.decodeData ? ("Record " + decodePanel.decodeData.record_num) : ""
                                                                color: "#60a5fa"; font.pixelSize: 11; font.bold: true; font.family: "Consolas"
                                                            }
                                                            Text {
                                                                text: decodePanel.decodeData ? decodePanel.decodeData.time_str : ""
                                                                color: "#4ade80"; font.pixelSize: 11; font.family: "Consolas"
                                                            }
                                                            Rectangle {
                                                                visible: decodePanel.decodeData && decodePanel.decodeData.msg_name
                                                                width: visible ? decodeMsgName.implicitWidth + 10 : 0; height: 16; radius: 4
                                                                color: rawLineDelegate.msgBadgeColor() ? rawLineDelegate.msgBadgeColor() + "25" : "#33415540"
                                                                Text {
                                                                    id: decodeMsgName; anchors.centerIn: parent
                                                                    text: decodePanel.decodeData ? decodePanel.decodeData.msg_name : ""
                                                                    color: rawLineDelegate.msgBadgeColor() || (colors.text || "#e2e8f0")
                                                                    font.pixelSize: 10; font.bold: true; font.family: "Consolas"
                                                                }
                                                            }
                                                            Text {
                                                                visible: decodePanel.decodeData && decodePanel.decodeData.cw
                                                                text: decodePanel.decodeData && decodePanel.decodeData.cw
                                                                    ? "RT" + decodePanel.decodeData.cw.rt + " SA" + decodePanel.decodeData.cw.sa + " " + decodePanel.decodeData.cw.tr + " WC" + decodePanel.decodeData.cw.wc
                                                                    : ""
                                                                color: "#fbbf24"; font.pixelSize: 10; font.family: "Consolas"
                                                            }
                                                            // Error/warn indicators
                                                            Text {
                                                                visible: decodePanel.decodeData && decodePanel.decodeData.error !== "n/a"
                                                                text: "ERR: " + (decodePanel.decodeData ? decodePanel.decodeData.error : "")
                                                                color: "#f87171"; font.pixelSize: 10; font.bold: true; font.family: "Consolas"
                                                            }
                                                            Text {
                                                                visible: decodePanel.decodeData && decodePanel.decodeData.warn !== "n/a"
                                                                text: "WARN: " + (decodePanel.decodeData ? decodePanel.decodeData.warn : "")
                                                                color: "#fbbf24"; font.pixelSize: 10; font.bold: true; font.family: "Consolas"
                                                            }
                                                            Item { Layout.fillWidth: true }
                                                        }

                                                        // Data words row
                                                        Text {
                                                            visible: decodePanel.decodeData && decodePanel.decodeData.words_hex && decodePanel.decodeData.words_hex.length > 0
                                                            text: decodePanel.decodeData ? "Data: " + decodePanel.decodeData.words_hex.join(" ") : ""
                                                            color: "#22d3ee"; font.pixelSize: 10; font.family: "Consolas"
                                                            width: parent.width; wrapMode: Text.WrapAnywhere
                                                        }

                                                        // Separator
                                                        Rectangle {
                                                            visible: decodePanel.decodeData && decodePanel.decodeData.decoded_fields && decodePanel.decodeData.decoded_fields.length > 0
                                                            width: parent.width; height: 1
                                                            color: (colors.border || "#334155") + "40"
                                                        }

                                                        // Decoded ICD fields
                                                        Repeater {
                                                            model: decodePanel.decodeData ? decodePanel.decodeData.decoded_fields : []

                                                            RowLayout {
                                                                width: decodePanelCol.width; spacing: 8; height: 16
                                                                required property var modelData
                                                                required property int index

                                                                Text {
                                                                    text: modelData.name
                                                                    color: colors.text || "#e2e8f0"
                                                                    font.pixelSize: 10; font.family: "Consolas"
                                                                    Layout.preferredWidth: 200; elide: Text.ElideRight
                                                                }
                                                                Text {
                                                                    text: modelData.value
                                                                    color: modelData.suppressed ? "#6b7280"
                                                                         : modelData.type === "flag" && modelData.value === "YES" ? "#f87171"
                                                                         : modelData.type === "flag" ? "#4ade80"
                                                                         : modelData.type === "enum" ? "#c084fc"
                                                                         : "#22d3ee"
                                                                    font.pixelSize: 10; font.family: "Consolas"; font.bold: !modelData.suppressed
                                                                    font.italic: modelData.suppressed || false
                                                                    Layout.preferredWidth: 140; elide: Text.ElideRight
                                                                }
                                                                Text {
                                                                    text: modelData.raw_hex
                                                                    color: (colors.textSecondary || "#94a3b8") + "80"
                                                                    font.pixelSize: 9; font.family: "Consolas"
                                                                    Layout.preferredWidth: 50
                                                                }
                                                                Text {
                                                                    text: modelData.type
                                                                    color: (colors.textSecondary || "#94a3b8") + "60"
                                                                    font.pixelSize: 9; font.family: "Consolas"
                                                                }
                                                                Item { Layout.fillWidth: true }
                                                            }
                                                        }

                                                        // Battery module decode (24 cells grid)
                                                        Column {
                                                            id: batModulesPanel
                                                            visible: decodePanel.decodeData && decodePanel.decodeData.bat_modules && decodePanel.decodeData.bat_modules.length > 0
                                                            width: parent.width
                                                            spacing: 1

                                                            // ── Title & assembly legend ──
                                                            Rectangle {
                                                                width: parent.width; height: 36
                                                                color: "#0f172a"; radius: 4
                                                                Column {
                                                                    anchors.fill: parent; anchors.margins: 4; spacing: 2
                                                                    Text {
                                                                        text: "\u26A1 F19 — Get All Cell Info  (FBK 0x13)  ·  24 Baterías \u00D7 5 Words"
                                                                        color: "#facc15"; font.pixelSize: 10; font.family: "Consolas"; font.bold: true
                                                                    }
                                                                    Text {
                                                                        text: "Payload: SA15(31w) + SA16(32w) + SA17(32w) + SA18(32w) = 127 words  \u2192  24 \u00D7 5 + 7 padding"
                                                                        color: "#64748b"; font.pixelSize: 8; font.family: "Consolas"
                                                                    }
                                                                }
                                                            }

                                                            // ── Formula map for conversion reference ──
                                                            property var formulaMap: ({
                                                                "Voltage": "raw / 15",
                                                                "Current": "(raw \u2212 32760) / 9.1",
                                                                "Temperature": "(raw \u2212 19500) / 0.65",
                                                                "SoC": "lo byte / 2.5",
                                                                "SOHC": "hi byte / 2.5",
                                                                "SOHR": "hi byte / 2.5"
                                                            })

                                                            // Header row
                                                            Row {
                                                                spacing: 0
                                                                Rectangle {
                                                                    width: 42; height: 32; color: "transparent"
                                                                    Text { anchors.centerIn: parent; text: "Bat"; color: "#94a3b8"; font.pixelSize: 9; font.family: "Consolas"; font.bold: true }
                                                                }
                                                                Repeater {
                                                                    model: decodePanel.decodeData && decodePanel.decodeData.bat_modules && decodePanel.decodeData.bat_modules.length > 0
                                                                         ? decodePanel.decodeData.bat_modules[0].fields : []
                                                                    Rectangle {
                                                                        required property var modelData
                                                                        width: modelData.name === "Voltage" || modelData.name === "Current" || modelData.name === "Temperature" ? 100 : 68
                                                                        height: 32; color: "transparent"
                                                                        Column {
                                                                            anchors.centerIn: parent; spacing: 1
                                                                            Text {
                                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                                text: modelData.name + (modelData.unit ? " (" + modelData.unit + ")" : "")
                                                                                color: "#94a3b8"; font.pixelSize: 9; font.family: "Consolas"; font.bold: true
                                                                            }
                                                                            Text {
                                                                                anchors.horizontalCenter: parent.horizontalCenter
                                                                                text: batModulesPanel.formulaMap[modelData.name] || ""
                                                                                color: "#facc1580"; font.pixelSize: 7; font.family: "Consolas"; font.italic: true
                                                                            }
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                            Rectangle { width: parent.width; height: 1; color: "#33415560" }

                                                            // Module rows
                                                            Repeater {
                                                                model: decodePanel.decodeData ? decodePanel.decodeData.bat_modules : []
                                                                Row {
                                                                    id: batModRow
                                                                    required property var modelData
                                                                    required property int index
                                                                    spacing: 0
                                                                    Rectangle {
                                                                        width: 42; height: 26
                                                                        color: batModRow.index % 2 === 0 ? "#1e293b40" : "transparent"
                                                                        Text {
                                                                            anchors.centerIn: parent
                                                                            text: ("0" + batModRow.modelData.module).slice(-2)
                                                                            color: "#60a5fa"; font.pixelSize: 10; font.family: "Consolas"; font.bold: true
                                                                        }
                                                                    }
                                                                    Repeater {
                                                                        model: batModRow.modelData.fields
                                                                        Rectangle {
                                                                            required property var modelData
                                                                            required property int index
                                                                            property bool isWide: modelData.name === "Voltage" || modelData.name === "Current" || modelData.name === "Temperature"
                                                                            width: isWide ? 100 : 68
                                                                            height: 26
                                                                            color: batModRow.index % 2 === 0 ? "#1e293b40" : "transparent"
                                                                            Column {
                                                                                anchors.centerIn: parent
                                                                                Text {
                                                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                                                    text: modelData.value
                                                                                    color: modelData.name === "Temperature" ? "#fb923c"
                                                                                         : modelData.name === "SoC" ? "#4ade80"
                                                                                         : modelData.name === "SOHC" || modelData.name === "SOHR" ? "#a78bfa"
                                                                                         : "#22d3ee"
                                                                                    font.pixelSize: 10; font.family: "Consolas"
                                                                                }
                                                                                Text {
                                                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                                                    text: modelData.raw_hex || ""
                                                                                    color: "#64748b"; font.pixelSize: 8; font.family: "Consolas"
                                                                                }
                                                                            }
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                ScrollBar.vertical: ScrollBar {
                                    policy: ScrollBar.AsNeeded
                                    contentItem: Rectangle { implicitWidth: 4; radius: 2; color: colors.textSecondary || "#94a3b8"; opacity: 0.4 }
                                }
                            }
                        }

                        // ── TAB 2: Charts (Canvas-based, smooth pan/zoom) ──
                        Item {
                            id: chartsView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: bus1553Container.currentTab === 2

                            property var allColumns: []
                            property var selectedCols: []
                            property bool chartReady: false
                            property bool showGrid: true
                            property bool showLegend: true
                            property bool showCrosshair: true
                            property bool snapCrosshair: false  // false=free pointer, true=snap to graph
                            property bool showStatsOverlay: false
                            property bool showCycles: false
                            property var cyclesData: null       // {cycles:[{start_x, end_x, idx, duration, vmin, vmax, delta}], name, unit}
                            property int xAxisMode: 0   // 0=seconds offset, 1=timestamp
                            property real chartT0: 0    // base timestamp (total seconds)

                            // ── Timeline mode ──
                            property var timelineIds: []        // graph IDs in timeline order
                            property string timelineMode: ""    // "" (off), "gaps", "consecutive"
                            property var timelineSegments: []   // [{graphId, name, startX, endX}]
                            property var thresholdCrossings: [] // [{thIdx, thValue, thColor, thLabel, crossings: [{x, color, name, up}]}]

                            // ── Advanced analysis state ──
                            property bool showAnomalies: false
                            property var anomalyRanges: []     // [{start_x, end_x, series_name}]
                            property bool showSegTrend: false
                            property var segTrendData: []      // [{start_x, end_x, slope, start_y, end_y, series_name}]
                            property int segTrendCount: 4
                            property var referenceData: null    // {x:[], y:[], name} loaded from CSV
                            property bool showThresholdTable: false
                            property var thresholdTableData: null // {crossings, summary}
                            property bool showEnhancedCycles: false
                            property var enhancedCyclesData: null // {cycles, degradation_rate, trend_slope}

                            function _loadAnomalies() {
                                if (!graphManager || panel.graphId === "" || selectedCols.length === 0) {
                                    anomalyRanges = []; return
                                }
                                var raw = graphManager.detect1553Anomalies(
                                    panel.graphId, JSON.stringify(selectedCols), 3.0, 200)
                                var d = JSON.parse(raw)
                                anomalyRanges = d.ranges || []
                                chartCanvas.requestPaint()
                            }

                            function _loadSegTrend() {
                                if (!graphManager || panel.graphId === "" || selectedCols.length === 0) {
                                    segTrendData = []; return
                                }
                                var raw = graphManager.segmentedTrend1553(
                                    panel.graphId, JSON.stringify(selectedCols), segTrendCount)
                                var d = JSON.parse(raw)
                                segTrendData = d.segments || []
                                chartCanvas.requestPaint()
                            }

                            function _loadThresholdTable() {
                                if (!graphManager || panel.graphId === "" || selectedCols.length === 0) {
                                    thresholdTableData = null; return
                                }
                                var thArr = []
                                for (var i = 0; i < chartThresholdsModel.count; i++) {
                                    thArr.push(chartThresholdsModel.get(i))
                                }
                                if (thArr.length === 0) { thresholdTableData = null; return }
                                var raw = graphManager.getThresholdCrossingsTable(
                                    panel.graphId, JSON.stringify(selectedCols), JSON.stringify(thArr))
                                thresholdTableData = JSON.parse(raw)
                            }

                            function _loadEnhancedCycles() {
                                if (!graphManager || panel.graphId === "" || selectedCols.length === 0) {
                                    enhancedCyclesData = null; return
                                }
                                var raw = graphManager.getEnhancedCycleStats(
                                    panel.graphId, JSON.stringify(selectedCols))
                                enhancedCyclesData = JSON.parse(raw)
                            }

                            // Chart data (loaded once from Python)
                            property var chartX: []
                            property var chartSeries: []  // [{y:[], name, unit, color, chartType}]

                            // Viewport (data coords)
                            property real vxMin: 0
                            property real vxMax: 1
                            property real vyMin: 0
                            property real vyMax: 1
                            // Full data range (for reset)
                            property real dxMin: 0
                            property real dxMax: 1
                            property real dyMin: 0
                            property real dyMax: 1

                            // ── BMS chart mode ──
                            property string bmsMode: ""
                            property int bmsGroup: -1
                            property var _savedChart: null
                            property string bmsTitle: ""
                            property var bmsTrendLines: []
                            property var bmsStatusLabels: null
                            property var bmsSummary: null
                            property string bmsChartStyle: ""  // "", "scatter", "line", "step"
                            // Log family for BMS: "com15", "1553-raw", "1553-text", ""
                            property string bmsLogType: ""

                            function enterBmsMode(chartType, grp) {
                                if (!graphManager || panel.graphId === "") return
                                // Refresh log type every call (cheap, avoids stale cache on graph change)
                                bmsLogType = graphManager.getBmsLogType(panel.graphId) || ""
                                if (bmsMode === chartType && bmsGroup === grp) {
                                    exitBmsMode(); return
                                }
                                // Save original state (only once)
                                if (!_savedChart) {
                                    var legendItems = []
                                    for (var i = 0; i < chartLegendModel.count; i++) {
                                        var it = chartLegendModel.get(i)
                                        legendItems.push({sName: it.sName, sColor: it.sColor, sUnit: it.sUnit})
                                    }
                                    _savedChart = {
                                        chartX: chartX, chartSeries: chartSeries, chartT0: chartT0,
                                        dxMin: dxMin, dxMax: dxMax, dyMin: dyMin, dyMax: dyMax,
                                        vxMin: vxMin, vxMax: vxMax, vyMin: vyMin, vyMax: vyMax,
                                        chartReady: chartReady, legendItems: legendItems
                                    }
                                }
                                var raw = graphManager.getBmsChartData(panel.graphId, chartType, grp)
                                if (raw === "{}") return
                                var d = JSON.parse(raw)
                                if (d.error) {
                                    console.log("BMS chart unavailable: " + d.error)
                                    if (toastManager) toastManager.show(d.error)
                                    return
                                }
                                chartX = d.x
                                chartSeries = d.series
                                chartT0 = d.t0 || 0
                                dxMin = d.xmin; dxMax = d.xmax
                                dyMin = d.ymin; dyMax = d.ymax
                                vxMin = d.xmin; vxMax = d.xmax
                                vyMin = d.ymin; vyMax = d.ymax
                                chartReady = true
                                bmsMode = chartType
                                bmsGroup = grp
                                bmsTitle = d.bmsTitle || ""
                                bmsTrendLines = d.bmsTrendLines || []
                                bmsStatusLabels = d.bmsStatusLabels || null
                                bmsSummary = d.bmsSummary || null
                                chartLegendModel.clear()
                                for (var j = 0; j < d.series.length; j++) {
                                    chartLegendModel.append({
                                        sName: d.series[j].name,
                                        sColor: d.series[j].color,
                                        sUnit: d.series[j].unit || ""
                                    })
                                }
                                chartCanvas.requestPaint()
                            }

                            function exitBmsMode() {
                                if (!_savedChart) return
                                chartX = _savedChart.chartX
                                chartSeries = _savedChart.chartSeries
                                chartT0 = _savedChart.chartT0
                                dxMin = _savedChart.dxMin; dxMax = _savedChart.dxMax
                                dyMin = _savedChart.dyMin; dyMax = _savedChart.dyMax
                                vxMin = _savedChart.vxMin; vxMax = _savedChart.vxMax
                                vyMin = _savedChart.vyMin; vyMax = _savedChart.vyMax
                                chartReady = _savedChart.chartReady
                                chartLegendModel.clear()
                                var li = _savedChart.legendItems || []
                                for (var k = 0; k < li.length; k++) {
                                    chartLegendModel.append(li[k])
                                }
                                _savedChart = null
                                bmsMode = ""; bmsGroup = -1
                                bmsTitle = ""; bmsTrendLines = []
                                bmsStatusLabels = null; bmsSummary = null
                                bmsChartStyle = ""
                                chartCanvas.requestPaint()
                            }

                            ListModel { id: chartColModel }

                            function loadColumns() {
                                if (allColumns.length > 0 || panel.graphId === "") return
                                allColumns = graphManager.get1553Columns(panel.graphId)
                                rebuildModel()
                            }

                            function rebuildModel() {
                                chartColModel.clear()
                                var lastGroup = ""
                                var groupLabels = {
                                    "hk_num": tr("charts_group_hk_num"),
                                    "hk_flag": tr("charts_group_hk_flag"),
                                    "bat": tr("charts_group_bat"),
                                    "fb": tr("charts_group_fb"),
                                    "cmd": tr("charts_group_cmd"),
                                    "raw": tr("charts_group_raw")
                                }
                                for (var i = 0; i < allColumns.length; i++) {
                                    var c = allColumns[i]
                                    var grp
                                    if (c._icd_msg === "hk") {
                                        grp = (c._field_type === "numeric") ? "hk_num" : "hk_flag"
                                    } else if (c._icd_msg === "bat_module") {
                                        grp = "bat"
                                    } else if (c._icd_msg === "fb") {
                                        grp = "fb"
                                    } else if (c._icd_msg === "cmd") {
                                        grp = "cmd"
                                    } else {
                                        grp = "raw"
                                    }
                                    if (grp !== lastGroup) {
                                        chartColModel.append({
                                            entryType: "group",
                                            label: groupLabels[grp] || grp,
                                            colIndex: -1, colUnit: "", selected: false
                                        })
                                        lastGroup = grp
                                    }
                                    chartColModel.append({
                                        entryType: "col",
                                        label: c.name,
                                        colIndex: c.index,
                                        colUnit: c.unit || "",
                                        selected: selectedCols.indexOf(c.index) >= 0
                                    })
                                }
                            }

                            function selectPreset(preset) {
                                var cols = []
                                for (var i = 0; i < allColumns.length; i++) {
                                    var c = allColumns[i]
                                    if (preset === "voltages" && c._icd_msg === "bat_module" && c.name.indexOf("Voltage") >= 0)
                                        cols.push(c.index)
                                    else if (preset === "currents" && c._icd_msg === "bat_module" && c.name.indexOf("Current") >= 0)
                                        cols.push(c.index)
                                    else if (preset === "temperature" && c._icd_msg === "bat_module" && c.name.indexOf("Temperature") >= 0)
                                        cols.push(c.index)
                                    else if (preset === "soc" && c._icd_msg === "bat_module" && c.name.indexOf("SoC") >= 0)
                                        cols.push(c.index)
                                    else if (preset === "sohc" && c._icd_msg === "bat_module" && c.name.indexOf("SOHC") >= 0)
                                        cols.push(c.index)
                                    else if (preset === "sohr" && c._icd_msg === "bat_module" && c.name.indexOf("SOHR") >= 0)
                                        cols.push(c.index)
                                    else if (preset === "hk_num" && c._icd_msg === "hk" && c._field_type === "numeric")
                                        cols.push(c.index)
                                    else if (preset === "hk_flag" && c._icd_msg === "hk" && (c._field_type === "enum" || c._field_type === "flag"))
                                        cols.push(c.index)
                                }
                                selectedCols = cols
                                rebuildModel()
                                doPlot()
                            }

                            function toggleCol(idx) {
                                var arr = selectedCols.slice()
                                var pos = arr.indexOf(idx)
                                if (pos >= 0) arr.splice(pos, 1)
                                else arr.push(idx)
                                selectedCols = arr
                                for (var i = 0; i < chartColModel.count; i++) {
                                    if (chartColModel.get(i).colIndex === idx) {
                                        chartColModel.setProperty(i, "selected", arr.indexOf(idx) >= 0)
                                        break
                                    }
                                }
                                plotTimer.restart()
                            }

                            function selectSameField(idx) {
                                // Find the column clicked — extract its field suffix (e.g. "Voltage")
                                var clicked = null
                                for (var i = 0; i < allColumns.length; i++) {
                                    if (allColumns[i].index === idx) { clicked = allColumns[i]; break }
                                }
                                if (!clicked || clicked._icd_msg !== "bat_module") { toggleCol(idx); return }
                                // Extract field name after last " – " (e.g. "Batería B01 – Voltage" → "Voltage")
                                var parts = clicked.name.split(" \u2013 ")
                                var fieldName = parts.length > 1 ? parts[parts.length - 1] : clicked.name
                                // Select all BAT columns with same field
                                var cols = []
                                for (var j = 0; j < allColumns.length; j++) {
                                    var c = allColumns[j]
                                    if (c._icd_msg === "bat_module" && c.name.indexOf(fieldName) >= 0)
                                        cols.push(c.index)
                                }
                                selectedCols = cols
                                rebuildModel()
                                doPlot()
                            }

                            function doPlot() {
                                if (selectedCols.length === 0) { chartReady = false; return }

                                var raw
                                if (timelineMode !== "" && timelineIds.length > 0) {
                                    // Timeline mode: merge multiple graphs
                                    raw = graphManager.get1553TimelineData(
                                        JSON.stringify(timelineIds),
                                        JSON.stringify(selectedCols), 4000, timelineMode)
                                } else {
                                    raw = graphManager.get1553ChartData(
                                        panel.graphId, JSON.stringify(selectedCols), 4000)
                                }
                                if (raw === "{}") { chartReady = false; return }
                                var d = JSON.parse(raw)
                                chartX = d.x
                                chartSeries = d.series
                                chartT0 = d.t0 || 0
                                timelineSegments = d.segments || []
                                dxMin = d.xmin; dxMax = d.xmax
                                dyMin = d.ymin; dyMax = d.ymax
                                vxMin = d.xmin; vxMax = d.xmax
                                vyMin = d.ymin; vyMax = d.ymax
                                chartReady = true
                                // Build legend
                                chartLegendModel.clear()
                                for (var i = 0; i < d.series.length; i++) {
                                    chartLegendModel.append({
                                        sName: d.series[i].name,
                                        sColor: d.series[i].color,
                                        sUnit: d.series[i].unit || ""
                                    })
                                }
                                chartCanvas.requestPaint()
                            }

                            function addToTimeline(gid, mode) {
                                // Add a graph to the timeline
                                var arr = timelineIds.slice()
                                if (arr.indexOf(gid) >= 0) return  // already in timeline
                                if (arr.length === 0) arr.push(panel.graphId)  // add current graph first
                                arr.push(gid)
                                timelineIds = arr
                                timelineMode = mode
                                if (selectedCols.length > 0) doPlot()
                            }

                            function removeFromTimeline(gid) {
                                var arr = timelineIds.slice()
                                var idx = arr.indexOf(gid)
                                if (idx >= 0) arr.splice(idx, 1)
                                timelineIds = arr
                                if (arr.length <= 1) {
                                    timelineIds = []
                                    timelineMode = ""
                                    timelineSegments = []
                                }
                                if (selectedCols.length > 0) doPlot()
                            }

                            function clearTimeline() {
                                timelineIds = []
                                timelineMode = ""
                                timelineSegments = []
                                if (selectedCols.length > 0) doPlot()
                            }

                            function _loadCycles() {
                                if (!graphManager || panel.graphId === "" || selectedCols.length === 0) {
                                    cyclesData = null; return
                                }
                                var raw = graphManager.detect1553Cycles(
                                    panel.graphId, JSON.stringify(selectedCols))
                                var d = JSON.parse(raw)
                                cyclesData = (d.cycles && d.cycles.length > 0) ? d : null
                                chartCanvas.requestPaint()
                            }

                            function resetView() {
                                vxMin = dxMin; vxMax = dxMax
                                vyMin = dyMin; vyMax = dyMax
                                chartCanvas.requestPaint()
                            }

                            function clearSelection() {
                                selectedCols = []
                                rebuildModel()
                                chartReady = false
                                clearTimeline()
                            }

                            Timer { id: plotTimer; interval: 300; onTriggered: chartsView.doPlot() }
                            ListModel { id: chartLegendModel }

                            // ── Timeline signal listener ──
                            Connections {
                                target: root
                                function onTimelineAdd(gid, mode) {
                                    if (panel.graphId === focusedGraphId && chartsView.visible) {
                                        chartsView.addToTimeline(gid, mode)
                                    }
                                }
                            }

                            // ── Canvas annotations ──
                            ListModel { id: chartThresholdsModel }  // {y, color, label}
                            ListModel { id: chartMarkersModel }     // {dataX, mcolor, label}
                
                            property int _cNextMarkerIdx: 0
                            readonly property var _cMarkerColors: ["#ef4444", "#f59e0b", "#10b981", "#3b82f6", "#ec4899", "#8b5cf6"]

                            function addCanvasThreshold() {
                                var midY = (vyMin + vyMax) / 2
                                chartThresholdsModel.append({y: midY, color: "#ef4444", label: "Límite"})
                                chartCanvas.requestPaint()
                            }
                            function addCanvasMarker() {
                                var midX = (vxMin + vxMax) / 2
                                var c = _cMarkerColors[_cNextMarkerIdx % _cMarkerColors.length]
                                _cNextMarkerIdx++
                                chartMarkersModel.append({dataX: midX, mcolor: c, label: ""})
                                chartCanvas.requestPaint()
                            }
                            function clearCanvasAnnotations() {
                                chartThresholdsModel.clear()
                                chartMarkersModel.clear()
                                _cNextMarkerIdx = 0
                                chartCanvas.requestPaint()
                            }

                            onVisibleChanged: { if (visible) loadColumns() }

                            RowLayout {
                                anchors.fill: parent
                                spacing: 0

                                // ── Left: Column Selector ──
                                Rectangle {
                                    Layout.preferredWidth: 250
                                    Layout.fillHeight: true
                                    color: (colors.surface || "#282840") + "60"
                                    radius: 6

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true; spacing: 6
                                            Image {
                                                source: iconSource("fa5s.list", colors.accent || "#06b6d4", 12)
                                                sourceSize: Qt.size(12, 12); smooth: true
                                            }
                                            Text {
                                                text: tr("charts_select_columns")
                                                color: colors.text || "#e2e8f0"
                                                font.pixelSize: 13; font.bold: true
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: chartsView.selectedCols.length + " sel."
                                                color: colors.accent || "#06b6d4"
                                                font.pixelSize: 10; font.family: "Consolas"
                                            }
                                        }

                                        Flow {
                                            Layout.fillWidth: true; spacing: 4
                                            Repeater {
                                                model: [
                                                    { label: "Voltajes", preset: "voltages", icon: "fa5s.bolt" },
                                                    { label: "Corrientes", preset: "currents", icon: "fa5s.plug" },
                                                    { label: "Temperatura", preset: "temperature", icon: "fa5s.thermometer-half" },
                                                    { label: "SoC", preset: "soc", icon: "fa5s.battery-three-quarters" },
                                                    { label: "SOHC", preset: "sohc", icon: "fa5s.heartbeat" },
                                                    { label: "SOHR", preset: "sohr", icon: "fa5s.shield-alt" },
                                                    { label: "HK Num.", preset: "hk_num", icon: "fa5s.satellite-dish" },
                                                    { label: "HK Estado", preset: "hk_flag", icon: "fa5s.flag" }
                                                ]
                                                Rectangle {
                                                    required property var modelData
                                                    width: pChipLbl.implicitWidth + 30; height: 24; radius: 12
                                                    color: pChipMa.containsMouse ? (colors.accent || "#06b6d4") + "40" : (colors.accent || "#06b6d4") + "18"
                                                    border.color: (colors.accent || "#06b6d4") + "60"; border.width: 1
                                                    Row {
                                                        anchors.centerIn: parent; spacing: 4
                                                        Image {
                                                            source: iconSource(modelData.icon, colors.accent || "#06b6d4", 10)
                                                            sourceSize: Qt.size(10, 10); smooth: true
                                                            anchors.verticalCenter: parent.verticalCenter
                                                        }
                                                        Text {
                                                            id: pChipLbl; text: modelData.label
                                                            color: colors.accent || "#06b6d4"; font.pixelSize: 10
                                                            anchors.verticalCenter: parent.verticalCenter
                                                        }
                                                    }
                                                    MouseArea { id: pChipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chartsView.selectPreset(modelData.preset) }
                                                }
                                            }
                                            Rectangle {
                                                visible: chartsView.selectedCols.length > 0
                                                width: clearChipLbl.implicitWidth + 20; height: 24; radius: 12
                                                color: clearChipMa.containsMouse ? "#ef444430" : "transparent"
                                                border.color: "#ef444460"; border.width: 1
                                                Text { id: clearChipLbl; anchors.centerIn: parent; text: tr("charts_clear"); color: "#ef4444"; font.pixelSize: 10 }
                                                MouseArea { id: clearChipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chartsView.clearSelection() }
                                            }
                                        }

                                        Rectangle { Layout.fillWidth: true; height: 1; color: (colors.border || "#334155") + "40" }

                                        ListView {
                                            Layout.fillWidth: true; Layout.fillHeight: true; clip: true
                                            model: chartColModel; spacing: 1
                                            delegate: Item {
                                                id: colDel
                                                required property int index
                                                required property string entryType
                                                required property string label
                                                required property int colIndex
                                                required property string colUnit
                                                required property bool selected
                                                width: ListView.view ? ListView.view.width : 0
                                                height: colDel.entryType === "group" ? 26 : 22
                                                Rectangle {
                                                    visible: colDel.entryType === "group"
                                                    anchors.fill: parent; radius: 4
                                                    color: (colors.accent || "#06b6d4") + "12"
                                                    Text { anchors.verticalCenter: parent.verticalCenter; x: 8; text: colDel.label; color: colors.accent || "#06b6d4"; font.pixelSize: 11; font.bold: true }
                                                }
                                                Rectangle {
                                                    visible: colDel.entryType === "col"
                                                    anchors.fill: parent; radius: 3
                                                    color: colItemMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                                    RowLayout {
                                                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 6; spacing: 6
                                                        Rectangle {
                                                            width: 14; height: 14; radius: 3
                                                            color: colDel.selected ? (colors.accent || "#06b6d4") : "transparent"
                                                            border.color: colDel.selected ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8") + "60"
                                                            border.width: 1
                                                            Text { anchors.centerIn: parent; text: "\u2713"; visible: colDel.selected; color: "#fff"; font.pixelSize: 9; font.bold: true }
                                                        }
                                                        Text { text: colDel.label; color: colors.text || "#e2e8f0"; font.pixelSize: 10; elide: Text.ElideMiddle; Layout.fillWidth: true }
                                                        Text { visible: colDel.colUnit !== ""; text: colDel.colUnit; color: (colors.textSecondary || "#94a3b8") + "60"; font.pixelSize: 9 }
                                                    }
                                                    MouseArea {
                                                        id: colItemMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: function(mouse) {
                                                            if (mouse.modifiers & Qt.ShiftModifier)
                                                                chartsView.selectSameField(colDel.colIndex)
                                                            else
                                                                chartsView.toggleCol(colDel.colIndex)
                                                        }
                                                    }
                                                }
                                            }
                                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; contentItem: Rectangle { implicitWidth: 3; radius: 1.5; color: colors.textSecondary || "#94a3b8"; opacity: 0.3 } }
                                        }
                                    }
                                }

                                Rectangle { width: 1; Layout.fillHeight: true; color: (colors.border || "#334155") + "60" }

                                // ── Right: Canvas Chart Area ──
                                Item {
                                    id: chartArea
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    // Plot margins (pixels)
                                    property real mLeft: 70
                                    property real mRight: 16
                                    property real mTop: 16
                                    property real mBottom: 36
                                    property real plotW: width - mLeft - mRight
                                    property real plotH: height - mTop - mBottom

                                    // Empty state
                                    Column {
                                        visible: !chartsView.chartReady
                                        anchors.centerIn: parent; spacing: 12
                                        Image {
                                            source: iconSource("fa5s.chart-line", (colors.textSecondary || "#94a3b8") + "30", 48)
                                            sourceSize: Qt.size(48, 48); smooth: true
                                            anchors.horizontalCenter: parent.horizontalCenter
                                        }
                                        Text {
                                            text: tr("charts_no_selection")
                                            color: (colors.textSecondary || "#94a3b8") + "80"
                                            font.pixelSize: 14
                                            anchors.horizontalCenter: parent.horizontalCenter
                                        }
                                    }

                                    // ── Canvas ──
                                    Canvas {
                                        id: chartCanvas
                                        anchors.fill: parent
                                        visible: chartsView.chartReady
                                        renderStrategy: Canvas.Threaded

                                        onWidthChanged: requestPaint()
                                        onHeightChanged: requestPaint()

                                        onPaint: {
                                            var ctx = getContext("2d")
                                            var w = width, h = height
                                            ctx.clearRect(0, 0, w, h)
                                            if (!chartsView.chartReady) return

                                            var xArr = chartsView.chartX
                                            var series = chartsView.chartSeries
                                            var n = xArr.length
                                            if (n < 2) return

                                            var ml = chartArea.mLeft, mt = chartArea.mTop
                                            var pw = chartArea.plotW, ph = chartArea.plotH
                                            var vxMin = chartsView.vxMin, vxMax = chartsView.vxMax
                                            var vyMin = chartsView.vyMin, vyMax = chartsView.vyMax
                                            var xRange = vxMax - vxMin || 1
                                            var yRange = vyMax - vyMin || 1

                                            // ── Background ──
                                            ctx.fillStyle = colors.graphBg || "#0f172a"
                                            ctx.fillRect(ml, mt, pw, ph)

                                            // ── Grid lines ──
                                            var showGrid = chartsView.showGrid
                                            var gridColor = colors.graphGrid || "#1e293b"
                                            ctx.lineWidth = 1

                                            // Y axis labels (+ grid if enabled)
                                            var yStep = _niceStep(yRange, 5)
                                            var yStart = Math.ceil(vyMin / yStep) * yStep
                                            ctx.font = "10px Consolas"
                                            ctx.fillStyle = (colors.textSecondary || "#94a3b8") + "b0"
                                            ctx.textAlign = "right"
                                            ctx.textBaseline = "middle"
                                            for (var yy = yStart; yy <= vyMax; yy += yStep) {
                                                var py = mt + ph - ((yy - vyMin) / yRange) * ph
                                                if (showGrid) {
                                                    ctx.strokeStyle = gridColor
                                                    ctx.beginPath(); ctx.moveTo(ml, py); ctx.lineTo(ml + pw, py); ctx.stroke()
                                                }
                                                ctx.fillText(_fmtAxis(yy), ml - 6, py)
                                            }

                                            // X axis labels (+ grid if enabled)
                                            var xStep = _niceStep(xRange, 6)
                                            var xStart = Math.ceil(vxMin / xStep) * xStep
                                            ctx.textAlign = "center"
                                            ctx.textBaseline = "top"
                                            for (var xx = xStart; xx <= vxMax; xx += xStep) {
                                                var px = ml + ((xx - vxMin) / xRange) * pw
                                                if (showGrid) {
                                                    ctx.strokeStyle = gridColor
                                                    ctx.beginPath(); ctx.moveTo(px, mt); ctx.lineTo(px, mt + ph); ctx.stroke()
                                                }
                                                var xLabel = chartsView.xAxisMode === 1 ? _fmtTimestamp(xx) : (_fmtAxis(xx) + "s")
                                                ctx.fillText(xLabel, px, mt + ph + 4)
                                            }

                                            // ── Plot border ──
                                            ctx.strokeStyle = (colors.border || "#334155") + "80"
                                            ctx.lineWidth = 1
                                            ctx.strokeRect(ml, mt, pw, ph)

                                            // ── Data series ──
                                            ctx.save()
                                            ctx.beginPath()
                                            ctx.rect(ml, mt, pw, ph)
                                            ctx.clip()

                                            // ── Cycle highlight bands ──
                                            if (chartsView.showCycles && chartsView.cyclesData) {
                                                var cyc = chartsView.cyclesData.cycles
                                                var cycColors = ["#3b82f6", "#10b981", "#f59e0b", "#ec4899", "#8b5cf6", "#06b6d4"]
                                                for (var ci = 0; ci < cyc.length; ci++) {
                                                    var cc = cyc[ci]
                                                    var cx1 = ml + ((cc.start_x - vxMin) / xRange) * pw
                                                    var cx2 = ml + ((cc.end_x - vxMin) / xRange) * pw
                                                    var cw = cx2 - cx1
                                                    if (cx2 < ml || cx1 > ml + pw) continue
                                                    var cCol = cycColors[ci % cycColors.length]
                                                    // Band fill
                                                    ctx.fillStyle = cCol + "15"
                                                    ctx.fillRect(cx1, mt, cw, ph)
                                                    // Border lines
                                                    ctx.strokeStyle = cCol + "50"
                                                    ctx.lineWidth = 1
                                                    ctx.setLineDash([4, 3])
                                                    ctx.beginPath(); ctx.moveTo(cx1, mt); ctx.lineTo(cx1, mt + ph); ctx.stroke()
                                                    ctx.beginPath(); ctx.moveTo(cx2, mt); ctx.lineTo(cx2, mt + ph); ctx.stroke()
                                                    ctx.setLineDash([])
                                                    // Cycle label at top
                                                    ctx.font = "bold 9px Consolas"
                                                    ctx.fillStyle = cCol
                                                    ctx.textAlign = "center"; ctx.textBaseline = "top"
                                                    var midCx = (cx1 + cx2) / 2
                                                    if (midCx > ml && midCx < ml + pw) {
                                                        ctx.fillText("C" + cc.idx, midCx, mt + 3)
                                                        // Duration below
                                                        ctx.font = "8px Consolas"
                                                        ctx.fillStyle = cCol + "c0"
                                                        var durTxt = cc.duration < 60 ? cc.duration.toFixed(0) + "s" : (cc.duration / 60).toFixed(1) + "m"
                                                        ctx.fillText(durTxt, midCx, mt + 14)
                                                    }
                                                }
                                            }

                                            // ── Timeline segment separators ──
                                            if (chartsView.timelineMode !== "" && chartsView.timelineSegments.length > 1) {
                                                var _segs = chartsView.timelineSegments
                                                var _segColors = ["#3b82f6", "#10b981", "#f59e0b", "#ec4899", "#8b5cf6", "#06b6d4"]
                                                for (var _si = 0; _si < _segs.length; _si++) {
                                                    var _seg = _segs[_si]
                                                    var _sx1 = ml + ((_seg.startX - vxMin) / xRange) * pw
                                                    var _sx2 = ml + ((_seg.endX - vxMin) / xRange) * pw
                                                    var _sCol = _segColors[_si % _segColors.length]
                                                    // Light background band
                                                    ctx.fillStyle = _sCol + "0a"
                                                    ctx.fillRect(_sx1, mt, _sx2 - _sx1, ph)
                                                    // Start separator line (skip first segment)
                                                    if (_si > 0) {
                                                        ctx.strokeStyle = _sCol + "60"
                                                        ctx.lineWidth = 1
                                                        ctx.setLineDash([5, 4])
                                                        ctx.beginPath(); ctx.moveTo(_sx1, mt); ctx.lineTo(_sx1, mt + ph); ctx.stroke()
                                                        ctx.setLineDash([])
                                                    }
                                                    // Segment name label at bottom
                                                    var _midSx = (_sx1 + _sx2) / 2
                                                    if (_midSx > ml && _midSx < ml + pw) {
                                                        ctx.font = "bold 9px Consolas"
                                                        ctx.fillStyle = _sCol
                                                        ctx.textAlign = "center"
                                                        ctx.textBaseline = "bottom"
                                                        ctx.fillText(_seg.name, _midSx, mt + ph - 4)
                                                    }
                                                }
                                            }

                                            // ── Anomaly highlight bands ──
                                            if (chartsView.showAnomalies && chartsView.anomalyRanges.length > 0) {
                                                for (var ai = 0; ai < chartsView.anomalyRanges.length; ai++) {
                                                    var ar = chartsView.anomalyRanges[ai]
                                                    var ax1 = ml + ((ar.start_x - vxMin) / xRange) * pw
                                                    var ax2 = ml + ((ar.end_x - vxMin) / xRange) * pw
                                                    if (ax2 < ml || ax1 > ml + pw) continue
                                                    ctx.fillStyle = "#ef444425"
                                                    ctx.fillRect(ax1, mt, ax2 - ax1, ph)
                                                    ctx.strokeStyle = "#ef444460"
                                                    ctx.lineWidth = 1
                                                    ctx.setLineDash([3, 2])
                                                    ctx.beginPath(); ctx.moveTo(ax1, mt); ctx.lineTo(ax1, mt + ph); ctx.stroke()
                                                    ctx.beginPath(); ctx.moveTo(ax2, mt); ctx.lineTo(ax2, mt + ph); ctx.stroke()
                                                    ctx.setLineDash([])
                                                    var aMid = (ax1 + ax2) / 2
                                                    if (aMid > ml && aMid < ml + pw) {
                                                        ctx.font = "bold 8px Consolas"
                                                        ctx.fillStyle = "#ef4444"
                                                        ctx.textAlign = "center"; ctx.textBaseline = "top"
                                                        ctx.fillText("⚠", aMid, mt + 2)
                                                    }
                                                }
                                            }

                                            // ── Segmented trend lines ──
                                            if (chartsView.showSegTrend && chartsView.segTrendData.length > 0) {
                                                var segColors = ["#f59e0b", "#ec4899", "#10b981", "#3b82f6"]
                                                for (var sti = 0; sti < chartsView.segTrendData.length; sti++) {
                                                    var seg = chartsView.segTrendData[sti]
                                                    var stx1 = ml + ((seg.start_x - vxMin) / xRange) * pw
                                                    var stx2 = ml + ((seg.end_x - vxMin) / xRange) * pw
                                                    var sty1 = mt + ph - ((seg.start_y - vyMin) / yRange) * ph
                                                    var sty2 = mt + ph - ((seg.end_y - vyMin) / yRange) * ph
                                                    var stCol = segColors[sti % segColors.length]
                                                    ctx.strokeStyle = stCol
                                                    ctx.lineWidth = 2.5
                                                    ctx.setLineDash([6, 3])
                                                    ctx.beginPath(); ctx.moveTo(stx1, sty1); ctx.lineTo(stx2, sty2); ctx.stroke()
                                                    ctx.setLineDash([])
                                                    // Slope label
                                                    var stMid = (stx1 + stx2) / 2
                                                    var stMidY = (sty1 + sty2) / 2
                                                    if (stMid > ml && stMid < ml + pw) {
                                                        ctx.font = "bold 9px Consolas"
                                                        ctx.fillStyle = stCol
                                                        ctx.textAlign = "center"; ctx.textBaseline = "bottom"
                                                        var slopeStr = seg.slope >= 0 ? "+" + seg.slope.toFixed(4) : seg.slope.toFixed(4)
                                                        ctx.fillText(slopeStr + "/s", stMid, stMidY - 3)
                                                    }
                                                }
                                            }

                                            // ── Reference overlay ──
                                            if (chartsView.referenceData && chartsView.referenceData.x && chartsView.referenceData.x.length > 1) {
                                                var ref = chartsView.referenceData
                                                ctx.strokeStyle = "#22c55e"
                                                ctx.lineWidth = 2
                                                ctx.setLineDash([8, 4])
                                                ctx.beginPath()
                                                var refStarted = false
                                                for (var ri = 0; ri < ref.x.length; ri++) {
                                                    var rpx = ml + ((ref.x[ri] - vxMin) / xRange) * pw
                                                    var rpy = mt + ph - ((ref.y[ri] - vyMin) / yRange) * ph
                                                    if (!refStarted) { ctx.moveTo(rpx, rpy); refStarted = true }
                                                    else ctx.lineTo(rpx, rpy)
                                                }
                                                ctx.stroke()
                                                ctx.setLineDash([])
                                                // Legend label
                                                ctx.font = "bold 10px Consolas"
                                                ctx.fillStyle = "#22c55e"
                                                ctx.textAlign = "right"; ctx.textBaseline = "top"
                                                ctx.fillText("REF: " + (ref.name || ""), ml + pw - 4, mt + 4)
                                            }

                                            for (var si = 0; si < series.length; si++) {
                                                var s = series[si]
                                                var yArr = s.y
                                                var effectiveType = chartsView.bmsChartStyle !== "" && chartsView.bmsMode !== "" ? chartsView.bmsChartStyle : (s.chartType || "line")
                                                var isStep = (effectiveType === "step")
                                                var isScatter = (effectiveType === "scatter")
                                                var isBar = (effectiveType === "bar")
                                                if (isBar) {
                                                    // ── Bar chart (histogram) ──
                                                    ctx.fillStyle = s.color
                                                    var nSeries = series.length
                                                    var slotW = pw / Math.max(1, n)
                                                    var barW = Math.max(2, slotW / Math.max(1, nSeries) * 0.8)
                                                    var y0 = mt + ph - ((0 - vyMin) / yRange) * ph
                                                    for (var j = 0; j < n && j < yArr.length; j++) {
                                                        var xv = xArr[j], yv = yArr[j]
                                                        if (xv !== xv || yv !== yv) continue
                                                        if (xv < vxMin || xv > vxMax) continue
                                                        var sx = ml + ((xv - vxMin) / xRange) * pw
                                                        var sy = mt + ph - ((yv - vyMin) / yRange) * ph
                                                        var offsetX = (si - (nSeries - 1) / 2) * barW
                                                        ctx.fillRect(sx - barW / 2 + offsetX, Math.min(sy, y0),
                                                                     barW, Math.abs(y0 - sy))
                                                    }
                                                } else if (isScatter) {
                                                    // ── Scatter dots ──
                                                    ctx.fillStyle = s.color
                                                    var dotR = series.length > 8 ? 2.5 : 3.5
                                                    for (var j = 0; j < n && j < yArr.length; j++) {
                                                        var xv = xArr[j], yv = yArr[j]
                                                        if (xv !== xv || yv !== yv) continue
                                                        if (xv < vxMin || xv > vxMax) continue
                                                        var sx = ml + ((xv - vxMin) / xRange) * pw
                                                        var sy = mt + ph - ((yv - vyMin) / yRange) * ph
                                                        if (sy >= mt && sy <= mt + ph) {
                                                            ctx.beginPath()
                                                            ctx.arc(sx, sy, dotR, 0, 2 * Math.PI)
                                                            ctx.fill()
                                                        }
                                                    }
                                                } else {
                                                    // ── Line / Step ──
                                                    ctx.strokeStyle = s.color
                                                    ctx.lineWidth = series.length > 8 ? 1.0 : 1.5
                                                    ctx.beginPath()
                                                    var started = false
                                                    var prevSx = 0, prevSy = 0
                                                    for (var j = 0; j < n && j < yArr.length; j++) {
                                                        var xv = xArr[j], yv = yArr[j]
                                                        // NaN check: break the line at segment boundaries
                                                        if (xv !== xv || yv !== yv) {
                                                            if (started) { ctx.stroke(); ctx.beginPath(); started = false }
                                                            continue
                                                        }
                                                        if (xv < vxMin || xv > vxMax) continue
                                                        var sx = ml + ((xv - vxMin) / xRange) * pw
                                                        var sy = mt + ph - ((yv - vyMin) / yRange) * ph
                                                        if (!started) {
                                                            ctx.moveTo(sx, sy); started = true
                                                        } else if (isStep) {
                                                            ctx.lineTo(sx, prevSy)
                                                            ctx.lineTo(sx, sy)
                                                        } else {
                                                            ctx.lineTo(sx, sy)
                                                        }
                                                        prevSx = sx; prevSy = sy
                                                    }
                                                    ctx.stroke()
                                                }
                                            }

                                            // ── BMS trend lines ──
                                            if (chartsView.bmsMode !== "" && chartsView.bmsTrendLines.length > 0) {
                                                for (var bti = 0; bti < chartsView.bmsTrendLines.length; bti++) {
                                                    var btl = chartsView.bmsTrendLines[bti]
                                                    ctx.strokeStyle = btl.color || "#ef4444"
                                                    ctx.lineWidth = 2
                                                    ctx.setLineDash([6, 3])
                                                    ctx.beginPath()
                                                    ctx.moveTo(ml + ((btl.x0 - vxMin) / xRange) * pw,
                                                               mt + ph - ((btl.y0 - vyMin) / yRange) * ph)
                                                    ctx.lineTo(ml + ((btl.x1 - vxMin) / xRange) * pw,
                                                               mt + ph - ((btl.y1 - vyMin) / yRange) * ph)
                                                    ctx.stroke()
                                                    ctx.setLineDash([])
                                                    if (btl.label) {
                                                        ctx.fillStyle = btl.color || "#ef4444"
                                                        ctx.font = "bold 10px Consolas"
                                                        ctx.textAlign = "left"
                                                        ctx.fillText(btl.label,
                                                            ml + ((btl.x1 - vxMin) / xRange) * pw + 4,
                                                            mt + ph - ((btl.y1 - vyMin) / yRange) * ph - 4)
                                                    }
                                                }
                                            }

                                            // ── BMS status labels & summary (balance timeline) ──
                                            if (chartsView.bmsMode !== "" && chartsView.bmsStatusLabels) {
                                                var stLbl = chartsView.bmsStatusLabels
                                                var stColors = {"0": "#64748b", "1": "#3b82f6", "2": "#f59e0b", "3": "#ef4444"}
                                                // Colored background bands for step series
                                                if (series.length > 0) {
                                                    var sd = series[0]
                                                    for (var bi = 0; bi < n - 1 && bi < sd.y.length - 1; bi++) {
                                                        var bx0 = ml + ((xArr[bi] - vxMin) / xRange) * pw
                                                        var bx1 = ml + ((xArr[bi + 1] - vxMin) / xRange) * pw
                                                        if (bx1 < ml || bx0 > ml + pw) continue
                                                        var bState = String(Math.round(sd.y[bi]))
                                                        ctx.fillStyle = (stColors[bState] || "#64748b") + "30"
                                                        ctx.fillRect(bx0, mt, bx1 - bx0, ph)
                                                    }
                                                }
                                                // Legend
                                                var sly = mt + 8
                                                ctx.font = "10px Consolas"; ctx.textAlign = "left"
                                                for (var sk in stColors) {
                                                    ctx.fillStyle = stColors[sk]
                                                    ctx.fillRect(ml + 10, sly, 12, 12)
                                                    ctx.fillStyle = "#e2e8f0"
                                                    ctx.fillText(stLbl[sk] || sk, ml + 26, sly + 10)
                                                    sly += 18
                                                }
                                                // Summary
                                                var bSumm = chartsView.bmsSummary
                                                if (bSumm) {
                                                    ctx.fillStyle = "#e2e8f0"; ctx.font = "11px Consolas"; ctx.textAlign = "left"
                                                    var ssy = mt + ph - 50
                                                    ctx.fillText("C2C: " + bSumm.c2c_frames + " (" + bSumm.c2c_pct + "%)", ml + 10, ssy)
                                                    ctx.fillText("P2C: " + bSumm.p2c_frames + " (" + bSumm.p2c_pct + "%)", ml + 10, ssy + 16)
                                                    ctx.fillText("Total: " + bSumm.total_frames, ml + 10, ssy + 32)
                                                }
                                            }

                                            // ── BMS title overlay ──
                                            if (chartsView.bmsMode !== "" && chartsView.bmsTitle) {
                                                ctx.font = "bold 12px Consolas"
                                                ctx.fillStyle = "#10b981"
                                                ctx.textAlign = "center"; ctx.textBaseline = "top"
                                                ctx.fillText("\uD83D\uDD0B " + chartsView.bmsTitle, ml + pw / 2, mt + 4)
                                            }

                                            // ── Vertical markers ──
                                            for (var mk = 0; mk < chartMarkersModel.count; mk++) {
                                                var marker = chartMarkersModel.get(mk)
                                                var mx2 = ml + ((marker.dataX - vxMin) / xRange) * pw
                                                ctx.strokeStyle = marker.mcolor || "#ef4444"
                                                ctx.lineWidth = 2
                                                ctx.setLineDash([6, 3])
                                                ctx.beginPath(); ctx.moveTo(mx2, mt); ctx.lineTo(mx2, mt + ph); ctx.stroke()
                                                ctx.setLineDash([])
                                                // Diamond handle at top
                                                ctx.fillStyle = marker.mcolor || "#ef4444"
                                                ctx.save()
                                                ctx.translate(mx2, mt + 1)
                                                ctx.rotate(Math.PI / 4)
                                                ctx.fillRect(-5, -5, 10, 10)
                                                ctx.restore()
                                                // Label
                                                if (marker.label) {
                                                    ctx.font = "bold 9px Consolas"
                                                    ctx.fillStyle = marker.mcolor || "#ef4444"
                                                    ctx.textAlign = "left"
                                                    ctx.textBaseline = "bottom"
                                                    ctx.fillText(marker.label, mx2 + 6, mt + 16)
                                                }
                                            }

                                            // ── Threshold lines (horizontal) ──
                                            var _allThCrossings = []
                                            for (var th = 0; th < chartThresholdsModel.count; th++) {
                                                var thr = chartThresholdsModel.get(th)
                                                var ty = mt + ph - ((thr.y - vyMin) / yRange) * ph
                                                if (ty < mt || ty > mt + ph) continue
                                                var thrColor = thr.color || "#ef4444"
                                                ctx.strokeStyle = thrColor
                                                ctx.lineWidth = 1.5
                                                ctx.setLineDash([6, 4])
                                                ctx.beginPath(); ctx.moveTo(ml, ty); ctx.lineTo(ml + pw, ty); ctx.stroke()
                                                ctx.setLineDash([])

                                                // ── Detect crossings with each series in visible viewport ──
                                                var crossings = []
                                                for (var ci = 0; ci < series.length; ci++) {
                                                    var cs = series[ci]
                                                    var cyArr = cs.y
                                                    var prevX = NaN, prevY = NaN
                                                    for (var cj = 0; cj < n && cj < cyArr.length; cj++) {
                                                        var cxv = xArr[cj], cyv = cyArr[cj]
                                                        if (cxv !== cxv || cyv !== cyv) { prevX = NaN; prevY = NaN; continue }
                                                        if (prevX === prevX && prevY === prevY) {
                                                            if ((prevY <= thr.y && cyv >= thr.y) || (prevY >= thr.y && cyv <= thr.y)) {
                                                                var denom = cyv - prevY
                                                                var crossX = (denom !== 0) ? prevX + (thr.y - prevY) / denom * (cxv - prevX) : cxv
                                                                if (crossX >= vxMin && crossX <= vxMax) {
                                                                    crossings.push({ x: crossX, seriesIdx: ci, color: cs.color, name: cs.name || ("S" + (ci + 1)), up: cyv > prevY })
                                                                }
                                                            }
                                                        }
                                                        prevX = cxv; prevY = cyv
                                                    }
                                                }

                                                // ── Draw crossing markers (circles on the threshold line) ──
                                                for (var cm = 0; cm < crossings.length; cm++) {
                                                    var cr = crossings[cm]
                                                    var crSx = ml + ((cr.x - vxMin) / xRange) * pw
                                                    ctx.beginPath()
                                                    ctx.arc(crSx, ty, 4, 0, 2 * Math.PI)
                                                    ctx.fillStyle = cr.color
                                                    ctx.fill()
                                                    ctx.strokeStyle = "#ffffff"
                                                    ctx.lineWidth = 1
                                                    ctx.stroke()
                                                    ctx.fillStyle = cr.color
                                                    ctx.font = "bold 10px sans-serif"
                                                    ctx.textAlign = "center"
                                                    ctx.textBaseline = cr.up ? "bottom" : "top"
                                                    ctx.fillText(cr.up ? "▲" : "▼", crSx, cr.up ? ty - 6 : ty + 6)
                                                }

                                                // ── Small threshold value badge on the line ──
                                                var thrTxt = (thr.label || "") + " " + _fmtAxis(thr.y)
                                                // (crossing count removed)
                                                ctx.font = "bold 9px Consolas"
                                                var tw = ctx.measureText(thrTxt).width
                                                ctx.fillStyle = thrColor + "30"
                                                ctx.fillRect(ml + pw - tw - 14, ty - 14, tw + 10, 13)
                                                ctx.fillStyle = thrColor
                                                ctx.textAlign = "right"
                                                ctx.textBaseline = "bottom"
                                                ctx.fillText(thrTxt, ml + pw - 6, ty - 3)

                                                // Store crossings for QML overlay
                                                _allThCrossings.push({ thIdx: th, thValue: thr.y, thColor: thrColor, thLabel: thr.label || "", crossings: crossings })
                                            }
                                            // Update the QML property with crossing data
                                            chartsView.thresholdCrossings = _allThCrossings

                                            ctx.restore()
                                        }

                                        // Helper: compute "nice" step size
                                        function _niceStep(range, targetLines) {
                                            var rough = range / targetLines
                                            var mag = Math.pow(10, Math.floor(Math.log10(rough)))
                                            var frac = rough / mag
                                            if (frac <= 1.5) return mag
                                            if (frac <= 3.5) return 2 * mag
                                            if (frac <= 7.5) return 5 * mag
                                            return 10 * mag
                                        }

                                        function _fmtAxis(v) {
                                            var a = Math.abs(v)
                                            if (a === 0) return "0"
                                            if (a >= 10000) return v.toFixed(0)
                                            if (a >= 100) return v.toFixed(1)
                                            if (a >= 1) return v.toFixed(2)
                                            return v.toPrecision(3)
                                        }

                                        function _fmtTimestamp(offsetS) {
                                            var total = chartsView.chartT0 + offsetS
                                            var days = Math.floor(total / 86400)
                                            var rem = total % 86400
                                            var hh = Math.floor(rem / 3600)
                                            rem = rem % 3600
                                            var mm = Math.floor(rem / 60)
                                            var ss = rem % 60
                                            var s_int = Math.floor(ss)
                                            var frac = Math.floor((ss - s_int) * 1000)
                                            function pad2(n) { return n < 10 ? "0" + n : "" + n }
                                            function pad3(n) { return n < 10 ? "00" + n : (n < 100 ? "0" + n : "" + n) }
                                            if (days > 0)
                                                return days + "d " + pad2(hh) + ":" + pad2(mm) + ":" + pad2(s_int) + "." + pad3(frac)
                                            return pad2(hh) + ":" + pad2(mm) + ":" + pad2(s_int) + "." + pad3(frac)
                                        }
                                    }

                                    // ── Mouse: Pan / Zoom / Crosshair ──
                                    MouseArea {
                                        id: chartMa
                                        anchors.fill: parent
                                        visible: chartsView.chartReady
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

                                        property bool panning: false
                                        property real plX: 0
                                        property real plY: 0
                                        property bool showCross: false
                                        property real crossX: 0
                                        property real crossY: 0
                                        property string crossLabel: ""

                                        onDoubleClicked: chartsView.resetView()

                                        onPressed: function(mouse) {
                                            if (mouse.button === Qt.RightButton) {
                                                chartContextMenu.popup()
                                                mouse.accepted = true
                                                return
                                            }
                                            if (mouse.button === Qt.LeftButton || mouse.button === Qt.MiddleButton) {
                                                panning = true; plX = mouse.x; plY = mouse.y
                                                cursorShape = Qt.ClosedHandCursor
                                            }
                                        }
                                        onReleased: function(mouse) {
                                            if (panning) { panning = false; cursorShape = Qt.CrossCursor }
                                        }

                                        onWheel: function(wheel) {
                                            var factor = wheel.angleDelta.y > 0 ? 0.8 : 1.25
                                            var ml = chartArea.mLeft, mt = chartArea.mTop
                                            var pw = chartArea.plotW, ph = chartArea.plotH
                                            // Mouse position in plot fraction
                                            var fx = Math.max(0, Math.min(1, (mouseX - ml) / pw))
                                            var fy = Math.max(0, Math.min(1, (mouseY - mt) / ph))
                                            var xR = chartsView.vxMax - chartsView.vxMin
                                            var yR = chartsView.vyMax - chartsView.vyMin
                                            var cx = chartsView.vxMin + fx * xR
                                            var cy = chartsView.vyMax - fy * yR
                                            chartsView.vxMin = cx - fx * xR * factor
                                            chartsView.vxMax = cx + (1 - fx) * xR * factor
                                            chartsView.vyMin = cy - (1 - fy) * yR * factor
                                            chartsView.vyMax = cy + fy * yR * factor
                                            chartCanvas.requestPaint()
                                        }

                                        onPositionChanged: function(mouse) {
                                            if (panning) {
                                                var dx = mouse.x - plX; var dy = mouse.y - plY
                                                plX = mouse.x; plY = mouse.y
                                                var pw = chartArea.plotW, ph = chartArea.plotH
                                                if (pw <= 0 || ph <= 0) return
                                                var xR = chartsView.vxMax - chartsView.vxMin
                                                var yR = chartsView.vyMax - chartsView.vyMin
                                                chartsView.vxMin -= (dx / pw) * xR
                                                chartsView.vxMax -= (dx / pw) * xR
                                                chartsView.vyMin += (dy / ph) * yR
                                                chartsView.vyMax += (dy / ph) * yR
                                                chartCanvas.requestPaint()
                                                showCross = false
                                                return
                                            }
                                            // Crosshair
                                            var mx = mouse.x, my = mouse.y
                                            var ml2 = chartArea.mLeft, mt2 = chartArea.mTop
                                            var pw2 = chartArea.plotW, ph2 = chartArea.plotH
                                            if (mx >= ml2 && mx <= ml2 + pw2 && my >= mt2 && my <= mt2 + ph2) {
                                                showCross = true
                                                var dataX = chartsView.vxMin + ((mx - ml2) / pw2) * (chartsView.vxMax - chartsView.vxMin)
                                                var dataY = chartsView.vyMax - ((my - mt2) / ph2) * (chartsView.vyMax - chartsView.vyMin)

                                                if (chartsView.snapCrosshair && chartsView.chartX.length > 0 && chartsView.chartSeries.length > 0) {
                                                    // Find nearest data point across all visible series
                                                    var xs = chartsView.chartX
                                                    var bestDist = Infinity, bestDx = dataX, bestDy = dataY
                                                    var xRange = chartsView.vxMax - chartsView.vxMin
                                                    var yRange = chartsView.vyMax - chartsView.vyMin
                                                    if (xRange <= 0) xRange = 1
                                                    if (yRange <= 0) yRange = 1
                                                    // Binary search for closest X index
                                                    var lo = 0, hi = xs.length - 1
                                                    while (lo < hi) {
                                                        var mid = (lo + hi) >> 1
                                                        if (xs[mid] < dataX) lo = mid + 1; else hi = mid
                                                    }
                                                    var iStart = Math.max(0, lo - 1)
                                                    var iEnd = Math.min(xs.length - 1, lo + 1)
                                                    for (var si = 0; si < chartsView.chartSeries.length; si++) {
                                                        var ys = chartsView.chartSeries[si].y
                                                        for (var ii = iStart; ii <= iEnd; ii++) {
                                                            var dx2 = (xs[ii] - dataX) / xRange
                                                            var dy2 = (ys[ii] - dataY) / yRange
                                                            var d = dx2 * dx2 + dy2 * dy2
                                                            if (d < bestDist) { bestDist = d; bestDx = xs[ii]; bestDy = ys[ii] }
                                                        }
                                                    }
                                                    dataX = bestDx; dataY = bestDy
                                                    // Convert snapped data coords back to screen
                                                    crossX = ml2 + ((dataX - chartsView.vxMin) / (chartsView.vxMax - chartsView.vxMin)) * pw2
                                                    crossY = mt2 + ((chartsView.vyMax - dataY) / (chartsView.vyMax - chartsView.vyMin)) * ph2
                                                } else {
                                                    crossX = mx; crossY = my
                                                }

                                                var xLbl = chartsView.xAxisMode === 1 ? chartCanvas._fmtTimestamp(dataX) : (chartCanvas._fmtAxis(dataX) + "s")
                                                crossLabel = xLbl + ", " + chartCanvas._fmtAxis(dataY)
                                            } else {
                                                showCross = false
                                            }
                                        }

                                        onExited: { showCross = false }
                                    }

                                    // Crosshair visuals
                                    Rectangle {
                                        visible: chartsView.showCrosshair && chartMa.showCross
                                        x: chartMa.crossX; y: chartArea.mTop
                                        width: 1; height: chartArea.plotH
                                        color: (colors.danger || "#ef4444") + "80"
                                    }
                                    Rectangle {
                                        visible: chartsView.showCrosshair && chartMa.showCross
                                        x: chartArea.mLeft; y: chartMa.crossY
                                        width: chartArea.plotW; height: 1
                                        color: (colors.danger || "#ef4444") + "80"
                                    }
                                    Rectangle {
                                        visible: chartsView.showCrosshair && chartMa.showCross
                                        x: Math.min(chartMa.crossX + 10, chartArea.width - crossTip.implicitWidth - 20)
                                        y: Math.max(chartArea.mTop, chartMa.crossY - 22)
                                        width: crossTip.implicitWidth + 12; height: 18; radius: 4
                                        color: Qt.rgba(0, 0, 0, 0.8)
                                        border.color: colors.accent || "#06b6d4"
                                        Text {
                                            id: crossTip; anchors.centerIn: parent
                                            text: chartMa.crossLabel
                                            color: colors.accent || "#06b6d4"
                                            font.pixelSize: 10; font.family: "Consolas"
                                        }
                                    }
                                    // Snap-point dot (only in snap mode)
                                    Rectangle {
                                        visible: chartsView.showCrosshair && chartMa.showCross && chartsView.snapCrosshair
                                        width: 10; height: 10; radius: 5
                                        x: chartMa.crossX - 5; y: chartMa.crossY - 5
                                        color: colors.accent || "#06b6d4"
                                        border.color: "#ffffff"; border.width: 1.5
                                    }

                                    // ═══════════════════════════════════════
                                    //  CANVAS THRESHOLD DRAG HANDLES
                                    // ═══════════════════════════════════════
                                    Repeater {
                                        model: chartThresholdsModel
                                        delegate: Item {
                                            id: cThreshDel
                                            anchors.fill: parent; z: 6
                                            visible: chartsView.chartReady
                                            required property var model
                                            required property int index
                                            property real py: {
                                                var yRange = chartsView.vyMax - chartsView.vyMin
                                                if (yRange <= 0) return -100
                                                return chartArea.mTop + chartArea.plotH - ((model.y - chartsView.vyMin) / yRange) * chartArea.plotH
                                            }
                                            property bool inView: py >= chartArea.mTop && py <= chartArea.mTop + chartArea.plotH

                                            // Drag handle (left side)
                                            Rectangle {
                                                visible: cThreshDel.inView
                                                x: chartArea.mLeft - 8
                                                y: cThreshDel.py - 5
                                                width: 10; height: 10; radius: 5
                                                color: cThreshDel.model.color || "#ef4444"
                                                border.color: "#ffffff"; border.width: 1

                                                MouseArea {
                                                    anchors.fill: parent; anchors.margins: -4
                                                    cursorShape: Qt.SizeVerCursor
                                                    drag.target: parent; drag.axis: Drag.YAxis
                                                    drag.minimumY: chartArea.mTop - 5
                                                    drag.maximumY: chartArea.mTop + chartArea.plotH - 5
                                                    onPositionChanged: {
                                                        if (drag.active) {
                                                            var newY = chartsView.vyMax - ((parent.y + 5 - chartArea.mTop) / chartArea.plotH) * (chartsView.vyMax - chartsView.vyMin)
                                                            chartThresholdsModel.setProperty(cThreshDel.index, "y", newY)
                                                            chartCanvas.requestPaint()
                                                        }
                                                    }
                                                }
                                            }

                                            // Delete button
                                            Rectangle {
                                                visible: cThreshDel.inView && cThDelMA.containsMouse
                                                x: chartArea.mLeft - 22; y: cThreshDel.py - 7
                                                width: 14; height: 14; radius: 7
                                                color: "#ef4444"
                                                Text { anchors.centerIn: parent; text: "×"; color: "#fff"; font.pixelSize: 10; font.bold: true }
                                                MouseArea {
                                                    id: cThDelMA; anchors.fill: parent; hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: { chartThresholdsModel.remove(cThreshDel.index); chartCanvas.requestPaint() }
                                                }
                                            }
                                        }
                                    }

                                    // ═══════════════════════════════════════
                                    //  CANVAS MARKER DRAG HANDLES
                                    // ═══════════════════════════════════════
                                    Repeater {
                                        model: chartMarkersModel
                                        delegate: Item {
                                            id: cMarkerDel
                                            anchors.fill: parent; z: 6
                                            visible: chartsView.chartReady
                                            required property var model
                                            required property int index
                                            property real px: {
                                                var xRange = chartsView.vxMax - chartsView.vxMin
                                                if (xRange <= 0) return -100
                                                return chartArea.mLeft + ((model.dataX - chartsView.vxMin) / xRange) * chartArea.plotW
                                            }
                                            property bool inView: px >= chartArea.mLeft && px <= chartArea.mLeft + chartArea.plotW

                                            // Drag handle (top diamond)
                                            Rectangle {
                                                visible: cMarkerDel.inView
                                                x: cMarkerDel.px - 6
                                                y: chartArea.mTop - 8
                                                width: 12; height: 12; rotation: 45
                                                color: cMarkerDel.model.mcolor || "#ef4444"

                                                MouseArea {
                                                    anchors.fill: parent; anchors.margins: -4
                                                    cursorShape: Qt.SizeHorCursor
                                                    drag.target: parent; drag.axis: Drag.XAxis
                                                    drag.minimumX: chartArea.mLeft - 6
                                                    drag.maximumX: chartArea.mLeft + chartArea.plotW - 6
                                                    onPositionChanged: {
                                                        if (drag.active) {
                                                            var newX = chartsView.vxMin + ((parent.x + 6 - chartArea.mLeft) / chartArea.plotW) * (chartsView.vxMax - chartsView.vxMin)
                                                            chartMarkersModel.setProperty(cMarkerDel.index, "dataX", newX)
                                                            chartCanvas.requestPaint()
                                                        }
                                                    }
                                                }
                                            }

                                            // Delete button
                                            Rectangle {
                                                visible: cMarkerDel.inView && cMkDelMA.containsMouse
                                                x: cMarkerDel.px - 7; y: chartArea.mTop - 24
                                                width: 14; height: 14; radius: 7
                                                color: cMarkerDel.model.mcolor || "#ef4444"
                                                Text { anchors.centerIn: parent; text: "×"; color: "#fff"; font.pixelSize: 10; font.bold: true }
                                                MouseArea {
                                                    id: cMkDelMA; anchors.fill: parent; hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: { chartMarkersModel.remove(cMarkerDel.index); chartCanvas.requestPaint() }
                                                }
                                            }
                                        }
                                    }

                                    // ── Legend (floating overlay, top-right) ──
                                    Item {
                                        id: legendFloat
                                        visible: chartsView.chartReady && chartsView.showLegend && chartLegendModel.count > 0 && chartLegendModel.count <= 30
                                        x: parent.width - width - 24; y: 24
                                        width: 160; height: 120
                                        z: 20

                                        property real contentScale: 1.0
                                        onWidthChanged: contentScale = width / 160
                                        onHeightChanged: contentScale = Math.min(contentScale, height / 120)

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 6; color: Qt.rgba(0, 0, 0, 0.6)
                                            border.color: (colors.border || "#334155") + "40"
                                            clip: true

                                            // ── Title bar (drag handle) ──
                                            Rectangle {
                                                id: legendTitleBar
                                                width: parent.width; height: 16 * legendFloat.contentScale
                                                color: Qt.rgba(1, 1, 1, 0.08); radius: 6
                                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "⠿ Leyenda"; color: (colors.textSecondary || "#94a3b8")
                                                    font.pixelSize: Math.max(7, 8 * legendFloat.contentScale); font.family: "Consolas"
                                                }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.SizeAllCursor
                                                    drag.target: legendFloat; drag.axis: Drag.XAndYAxis
                                                    drag.minimumX: 0; drag.minimumY: 0
                                                    drag.maximumX: chartArea.width - legendFloat.width
                                                    drag.maximumY: chartArea.height - legendFloat.height
                                                }
                                            }

                                            Flickable {
                                                x: 4; y: legendTitleBar.height + 2
                                                width: parent.width - 8
                                                height: parent.height - legendTitleBar.height - 6
                                                contentWidth: legendCol.width; contentHeight: legendCol.height
                                                clip: true; boundsBehavior: Flickable.StopAtBounds

                                                Column {
                                                    id: legendCol; spacing: Math.max(1, 2 * legendFloat.contentScale)
                                                    Repeater {
                                                        model: chartLegendModel
                                                        Row {
                                                            spacing: 4 * legendFloat.contentScale
                                                            required property var model
                                                            Rectangle {
                                                                width: Math.max(6, 12 * legendFloat.contentScale)
                                                                height: Math.max(2, 3 * legendFloat.contentScale)
                                                                radius: 1; color: model.sColor
                                                                anchors.verticalCenter: parent.verticalCenter
                                                            }
                                                            Text {
                                                                text: model.sName + (model.sUnit ? " (" + model.sUnit + ")" : "")
                                                                color: colors.text || "#e2e8f0"
                                                                font.pixelSize: Math.max(7, 9 * legendFloat.contentScale); font.family: "Consolas"
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            // ── Resize handle (bottom-right) ──
                                            Rectangle {
                                                anchors.right: parent.right; anchors.bottom: parent.bottom
                                                width: 12; height: 12; color: "transparent"
                                                Text { anchors.centerIn: parent; text: "⋱"; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 10 }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.SizeFDiagCursor
                                                    property real startW; property real startH
                                                    property real startMx; property real startMy
                                                    onPressed: function(mouse) { startW = legendFloat.width; startH = legendFloat.height; startMx = mapToItem(chartArea, mouse.x, mouse.y).x; startMy = mapToItem(chartArea, mouse.x, mouse.y).y }
                                                    onPositionChanged: function(mouse) {
                                                        if (!pressed) return
                                                        var pt = mapToItem(chartArea, mouse.x, mouse.y)
                                                        legendFloat.width = Math.max(80, startW + pt.x - startMx)
                                                        legendFloat.height = Math.max(40, startH + pt.y - startMy)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // ── Stats overlay (top-left) ──

                                    // ── Timeline indicator badge (floating, bottom-left) ──
                                    Item {
                                        id: timelineFloat
                                        visible: chartsView.timelineMode !== "" && chartsView.timelineSegments.length > 0
                                        x: chartArea.mLeft + 8; y: parent.height - height - 28
                                        width: 200; height: 80
                                        z: 20

                                        property real contentScale: 1.0
                                        onWidthChanged: contentScale = width / 200
                                        onHeightChanged: contentScale = Math.min(contentScale, height / 80)

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 6; color: Qt.rgba(0.02, 0.04, 0.10, 0.85)
                                            border.color: "#3b82f680"
                                            clip: true

                                            // ── Title bar ──
                                            Rectangle {
                                                id: tlTitleBar
                                                width: parent.width; height: 16 * timelineFloat.contentScale
                                                color: Qt.rgba(1, 1, 1, 0.08); radius: 6
                                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                                                Row {
                                                    anchors.centerIn: parent; spacing: 4
                                                    Text {
                                                        text: "⠿ Timeline"; color: "#3b82f6"
                                                        font.pixelSize: Math.max(7, 8 * timelineFloat.contentScale); font.bold: true
                                                    }
                                                    Rectangle {
                                                        width: 12; height: 12; radius: 6
                                                        color: _tlCloseMa.containsMouse ? "#ef4444" : "#ef444440"
                                                        Text { anchors.centerIn: parent; text: "\u00d7"; color: "#fff"; font.pixelSize: 9; font.bold: true }
                                                        MouseArea { id: _tlCloseMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chartsView.clearTimeline() }
                                                    }
                                                }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.SizeAllCursor; z: -1
                                                    drag.target: timelineFloat; drag.axis: Drag.XAndYAxis
                                                    drag.minimumX: 0; drag.minimumY: 0
                                                    drag.maximumX: chartArea.width - timelineFloat.width
                                                    drag.maximumY: chartArea.height - timelineFloat.height
                                                }
                                            }

                                            Flickable {
                                                x: 4; y: tlTitleBar.height + 2
                                                width: parent.width - 8
                                                height: parent.height - tlTitleBar.height - 6
                                                contentWidth: _tlBadgeCol.width; contentHeight: _tlBadgeCol.height
                                                clip: true; boundsBehavior: Flickable.StopAtBounds

                                                Column {
                                                    id: _tlBadgeCol; spacing: Math.max(1, 3 * timelineFloat.contentScale)

                                                    Row {
                                                        spacing: 4 * timelineFloat.contentScale
                                                        Image {
                                                            source: iconSource("fa5s.layer-group", "#3b82f6", 10)
                                                            sourceSize: Qt.size(10 * timelineFloat.contentScale, 10 * timelineFloat.contentScale); smooth: true
                                                            anchors.verticalCenter: parent.verticalCenter
                                                        }
                                                        Text {
                                                            text: "Timeline (" + (chartsView.timelineMode === "gaps" ? tr("timeline_gaps") : tr("timeline_consecutive")) + ")"
                                                            color: "#3b82f6"; font.pixelSize: Math.max(7, 10 * timelineFloat.contentScale); font.bold: true
                                                        }
                                                    }

                                                    Repeater {
                                                        model: chartsView.timelineSegments.length
                                                        Row {
                                                            required property int index
                                                            spacing: 4 * timelineFloat.contentScale
                                                            property var seg: chartsView.timelineSegments[index] || {}
                                                            property var _segColors: ["#3b82f6", "#10b981", "#f59e0b", "#ec4899", "#8b5cf6", "#06b6d4"]
                                                            Rectangle { width: Math.max(4, 8 * timelineFloat.contentScale); height: Math.max(4, 8 * timelineFloat.contentScale); radius: 2; color: _segColors[index % _segColors.length]; anchors.verticalCenter: parent.verticalCenter }
                                                            Text { text: seg.name || ""; color: colors.text || "#e2e8f0"; font.pixelSize: Math.max(7, 9 * timelineFloat.contentScale) }
                                                        }
                                                    }
                                                }
                                            }

                                            // ── Resize handle ──
                                            Rectangle {
                                                anchors.right: parent.right; anchors.bottom: parent.bottom
                                                width: 12; height: 12; color: "transparent"
                                                Text { anchors.centerIn: parent; text: "⋱"; color: "#3b82f6"; font.pixelSize: 10 }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.SizeFDiagCursor
                                                    property real startW; property real startH; property real startMx; property real startMy
                                                    onPressed: function(mouse) { startW = timelineFloat.width; startH = timelineFloat.height; startMx = mapToItem(chartArea, mouse.x, mouse.y).x; startMy = mapToItem(chartArea, mouse.x, mouse.y).y }
                                                    onPositionChanged: function(mouse) {
                                                        if (!pressed) return
                                                        var pt = mapToItem(chartArea, mouse.x, mouse.y)
                                                        timelineFloat.width = Math.max(80, startW + pt.x - startMx)
                                                        timelineFloat.height = Math.max(40, startH + pt.y - startMy)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // ── Stats overlay (floating, top-left) ──
                                    Item {
                                        id: statsFloat
                                        visible: chartsView.chartReady && chartsView.showStatsOverlay && chartsView.chartSeries.length > 0
                                        x: chartArea.mLeft + 8; y: chartArea.mTop + 8
                                        width: 260; height: 180
                                        z: 20

                                        property real contentScale: 1.0
                                        onWidthChanged: contentScale = width / 260
                                        onHeightChanged: contentScale = Math.min(contentScale, height / 180)

                                        Rectangle {
                                            id: statsOverlay
                                            anchors.fill: parent
                                            radius: 6; color: Qt.rgba(0.03, 0.04, 0.08, 0.85)
                                            border.color: (colors.accent || "#06b6d4") + "60"
                                            clip: true

                                            property var stats: {
                                                if (!chartsView.showStatsOverlay || !chartsView.chartReady) return []
                                                var xArr = chartsView.chartX
                                                var result = []
                                                for (var si = 0; si < chartsView.chartSeries.length; si++) {
                                                    var s = chartsView.chartSeries[si]
                                                    var yArr = s.y
                                                    var mn = Infinity, mx = -Infinity, sum = 0, cnt = 0, sumSq = 0
                                                    for (var j = 0; j < xArr.length && j < yArr.length; j++) {
                                                        if (xArr[j] < chartsView.vxMin || xArr[j] > chartsView.vxMax) continue
                                                        var v = yArr[j]
                                                        if (v !== v) continue
                                                        if (v < mn) mn = v
                                                        if (v > mx) mx = v
                                                        sum += v; sumSq += v * v; cnt++
                                                    }
                                                    if (cnt === 0) continue
                                                    var avg = sum / cnt
                                                    var std = Math.sqrt(Math.max(0, sumSq / cnt - avg * avg))
                                                    result.push({name: s.name, color: s.color, min: mn, max: mx, avg: avg, std: std, n: cnt})
                                                }
                                                return result
                                            }

                                            // ── Title bar ──
                                            Rectangle {
                                                id: statsTitleBar
                                                width: parent.width; height: 16 * statsFloat.contentScale
                                                color: Qt.rgba(1, 1, 1, 0.08); radius: 6
                                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "⠿ Estadísticas (vista)"; color: colors.accent || "#06b6d4"
                                                    font.pixelSize: Math.max(7, 8 * statsFloat.contentScale); font.family: "Consolas"; font.bold: true
                                                }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.SizeAllCursor
                                                    drag.target: statsFloat; drag.axis: Drag.XAndYAxis
                                                    drag.minimumX: 0; drag.minimumY: 0
                                                    drag.maximumX: chartArea.width - statsFloat.width
                                                    drag.maximumY: chartArea.height - statsFloat.height
                                                }
                                            }

                                            // ── Legend bar ──
                                            Rectangle {
                                                id: statsLegendBar
                                                x: 0; y: statsTitleBar.height
                                                width: parent.width; height: statsLegendRow.implicitHeight + 4
                                                color: Qt.rgba(1, 1, 1, 0.04)
                                                Row {
                                                    id: statsLegendRow
                                                    anchors.centerIn: parent
                                                    spacing: 6 * statsFloat.contentScale
                                                    property real fs: Math.max(6, 7 * statsFloat.contentScale)
                                                    Text { text: "Min:"; color: "#4ade80"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas"; font.bold: true }
                                                    Text { text: "m\u00edn"; color: "#64748b"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas" }
                                                    Text { text: "|"; color: "#334155"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas" }
                                                    Text { text: "Max:"; color: "#f87171"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas"; font.bold: true }
                                                    Text { text: "m\u00e1x"; color: "#64748b"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas" }
                                                    Text { text: "|"; color: "#334155"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas" }
                                                    Text { text: "\u03bc:"; color: "#60a5fa"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas"; font.bold: true }
                                                    Text { text: "media"; color: "#64748b"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas" }
                                                    Text { text: "|"; color: "#334155"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas" }
                                                    Text { text: "\u03c3:"; color: "#fbbf24"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas"; font.bold: true }
                                                    Text { text: "desv."; color: "#64748b"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas" }
                                                    Text { text: "|"; color: "#334155"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas" }
                                                    Text { text: "N:"; color: "#94a3b8"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas"; font.bold: true }
                                                    Text { text: "puntos"; color: "#64748b"; font.pixelSize: statsLegendRow.fs; font.family: "Consolas" }
                                                }
                                            }

                                            Flickable {
                                                x: 4; y: statsTitleBar.height + statsLegendBar.height + 4
                                                width: parent.width - 8
                                                height: parent.height - statsTitleBar.height - statsLegendBar.height - 8
                                                contentWidth: chartStatsCol.width; contentHeight: chartStatsCol.height
                                                clip: true; boundsBehavior: Flickable.StopAtBounds

                                                Column {
                                                    id: chartStatsCol; spacing: Math.max(2, 4 * statsFloat.contentScale)
                                                    Repeater {
                                                        model: statsOverlay.stats.length || 0
                                                        Column {
                                                            spacing: 1
                                                            property var st: statsOverlay.stats[index]
                                                            Row {
                                                                spacing: 4 * statsFloat.contentScale
                                                                Rectangle { width: Math.max(4, 8 * statsFloat.contentScale); height: Math.max(4, 8 * statsFloat.contentScale); radius: 2; color: st ? st.color : "#888"; anchors.verticalCenter: parent.verticalCenter }
                                                                Text { text: st ? st.name : ""; color: "#e2e8f0"; font.pixelSize: Math.max(7, 9 * statsFloat.contentScale); font.family: "Consolas"; font.bold: true }
                                                            }
                                                            Text {
                                                                text: st ? ("  Min: " + st.min.toFixed(2) + "  Max: " + st.max.toFixed(2)) : ""
                                                                color: "#94a3b8"; font.pixelSize: Math.max(7, 9 * statsFloat.contentScale); font.family: "Consolas"
                                                            }
                                                            Text {
                                                                text: st ? ("  μ: " + st.avg.toFixed(2) + "  σ: " + st.std.toFixed(2) + "  N: " + st.n) : ""
                                                                color: "#94a3b8"; font.pixelSize: Math.max(7, 9 * statsFloat.contentScale); font.family: "Consolas"
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            // ── Resize handle ──
                                            Rectangle {
                                                anchors.right: parent.right; anchors.bottom: parent.bottom
                                                width: 12; height: 12; color: "transparent"
                                                Text { anchors.centerIn: parent; text: "⋱"; color: colors.accent || "#06b6d4"; font.pixelSize: 10 }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.SizeFDiagCursor
                                                    property real startW; property real startH; property real startMx; property real startMy
                                                    onPressed: function(mouse) { startW = statsFloat.width; startH = statsFloat.height; startMx = mapToItem(chartArea, mouse.x, mouse.y).x; startMy = mapToItem(chartArea, mouse.x, mouse.y).y }
                                                    onPositionChanged: function(mouse) {
                                                        if (!pressed) return
                                                        var pt = mapToItem(chartArea, mouse.x, mouse.y)
                                                        statsFloat.width = Math.max(100, startW + pt.x - startMx)
                                                        statsFloat.height = Math.max(50, startH + pt.y - startMy)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // ── Cycles info overlay (floating, bottom-left) ──
                                    Item {
                                        id: cyclesFloat
                                        visible: chartsView.showCycles && chartsView.cyclesData !== null
                                        x: chartArea.mLeft + 8
                                        y: chartArea.mTop + chartArea.plotH - height - 20
                                        width: 260; height: 130
                                        z: 20

                                        property real contentScale: 1.0
                                        onWidthChanged: contentScale = width / 260
                                        onHeightChanged: contentScale = Math.min(contentScale, height / 130)

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 6; color: Qt.rgba(0.03, 0.04, 0.08, 0.85)
                                            border.color: "#3b82f660"
                                            clip: true

                                            // ── Title bar ──
                                            Rectangle {
                                                id: cyclesTitleBar
                                                width: parent.width; height: 16 * cyclesFloat.contentScale
                                                color: Qt.rgba(1, 1, 1, 0.08); radius: 6
                                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "⠿ " + (chartsView.cyclesData ? ("Ciclos detectados: " + chartsView.cyclesData.cycles.length) : "Ciclos")
                                                    color: "#3b82f6"
                                                    font.pixelSize: Math.max(7, 8 * cyclesFloat.contentScale); font.family: "Consolas"; font.bold: true
                                                }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.SizeAllCursor
                                                    drag.target: cyclesFloat; drag.axis: Drag.XAndYAxis
                                                    drag.minimumX: 0; drag.minimumY: 0
                                                    drag.maximumX: chartArea.width - cyclesFloat.width
                                                    drag.maximumY: chartArea.height - cyclesFloat.height
                                                }
                                            }

                                            Flickable {
                                                x: 4; y: cyclesTitleBar.height + 2
                                                width: parent.width - 8
                                                height: parent.height - cyclesTitleBar.height - 6
                                                contentWidth: cyclesInfoCol.width; contentHeight: cyclesInfoCol.height
                                                clip: true; boundsBehavior: Flickable.StopAtBounds

                                                Column {
                                                    id: cyclesInfoCol; spacing: Math.max(1, 2 * cyclesFloat.contentScale)
                                                    Repeater {
                                                        model: chartsView.cyclesData ? Math.min(chartsView.cyclesData.cycles.length, 10) : 0
                                                        Text {
                                                            property var cc: chartsView.cyclesData.cycles[index]
                                                            property var cycColors: ["#3b82f6", "#10b981", "#f59e0b", "#ec4899", "#8b5cf6", "#06b6d4"]
                                                            text: "C" + cc.idx + ": " +
                                                                  (cc.duration < 60 ? cc.duration.toFixed(0) + "s" : (cc.duration / 60).toFixed(1) + "m") +
                                                                  "  Δ" + cc.delta.toFixed(2) +
                                                                  "  [" + cc.vmin.toFixed(1) + " → " + cc.vmax.toFixed(1) + "]"
                                                            color: cycColors[index % cycColors.length]
                                                            font.pixelSize: Math.max(7, 9 * cyclesFloat.contentScale); font.family: "Consolas"
                                                        }
                                                    }
                                                    Text {
                                                        visible: chartsView.cyclesData && chartsView.cyclesData.cycles.length > 10
                                                        text: "  ... +" + (chartsView.cyclesData ? chartsView.cyclesData.cycles.length - 10 : 0) + " más"
                                                        color: "#64748b"; font.pixelSize: Math.max(7, 9 * cyclesFloat.contentScale); font.family: "Consolas"
                                                    }
                                                }
                                            }

                                            // ── Resize handle ──
                                            Rectangle {
                                                anchors.right: parent.right; anchors.bottom: parent.bottom
                                                width: 12; height: 12; color: "transparent"
                                                Text { anchors.centerIn: parent; text: "⋱"; color: "#3b82f6"; font.pixelSize: 10 }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.SizeFDiagCursor
                                                    property real startW; property real startH; property real startMx; property real startMy
                                                    onPressed: function(mouse) { startW = cyclesFloat.width; startH = cyclesFloat.height; startMx = mapToItem(chartArea, mouse.x, mouse.y).x; startMy = mapToItem(chartArea, mouse.x, mouse.y).y }
                                                    onPositionChanged: function(mouse) {
                                                        if (!pressed) return
                                                        var pt = mapToItem(chartArea, mouse.x, mouse.y)
                                                        cyclesFloat.width = Math.max(100, startW + pt.x - startMx)
                                                        cyclesFloat.height = Math.max(50, startH + pt.y - startMy)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // ── Threshold crossings overlay (floating, top-right below legend) ──
                                    Item {
                                        id: threshCrossFloat
                                        visible: chartsView.thresholdCrossings.length > 0
                                        x: parent.width - width - 24; y: legendFloat.visible ? legendFloat.y + legendFloat.height + 8 : 24
                                        width: 320; height: 200
                                        z: 20

                                        property real contentScale: 1.0
                                        onWidthChanged: contentScale = width / 320
                                        onHeightChanged: contentScale = Math.min(contentScale, height / 200)

                                        // Build per-series crossing list with individual times
                                        property var crossingSummary: {
                                            var result = []
                                            var tc = chartsView.thresholdCrossings
                                            for (var t = 0; t < tc.length; t++) {
                                                var th = tc[t]
                                                // Group crossings by series, keeping individual times
                                                var grouped = {}
                                                for (var c = 0; c < th.crossings.length; c++) {
                                                    var cr = th.crossings[c]
                                                    var k = cr.seriesIdx
                                                    if (!grouped[k]) grouped[k] = { name: cr.name, color: cr.color, times: [] }
                                                    grouped[k].times.push(cr.x)
                                                }
                                                var seriesList = []
                                                for (var sk in grouped) {
                                                    grouped[sk].times.sort(function(a,b) { return a - b })
                                                    seriesList.push(grouped[sk])
                                                }
                                                // Sort series by name
                                                seriesList.sort(function(a,b) { return a.name < b.name ? -1 : 1 })
                                                result.push({ thValue: th.thValue, thColor: th.thColor, thLabel: th.thLabel, total: th.crossings.length, series: seriesList })
                                            }
                                            return result
                                        }

                                        // Format time for display
                                        function fmtTime(t) {
                                            if (t < 60) return t.toFixed(1) + "s"
                                            if (t < 3600) return (t / 60).toFixed(1) + "m"
                                            return (t / 3600).toFixed(2) + "h"
                                        }

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 6; color: Qt.rgba(0.03, 0.02, 0.06, 0.85)
                                            border.color: "#ef444460"
                                            clip: true

                                            // ── Title bar ──
                                            Rectangle {
                                                id: threshCrossTitleBar
                                                width: parent.width; height: 16 * threshCrossFloat.contentScale
                                                color: Qt.rgba(1, 1, 1, 0.08); radius: 6
                                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.radius; color: parent.color }
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "⠿ Cruces de umbral"; color: "#ef4444"
                                                    font.pixelSize: Math.max(7, 8 * threshCrossFloat.contentScale); font.family: "Consolas"; font.bold: true
                                                }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.SizeAllCursor
                                                    drag.target: threshCrossFloat; drag.axis: Drag.XAndYAxis
                                                    drag.minimumX: 0; drag.minimumY: 0
                                                    drag.maximumX: chartArea.width - threshCrossFloat.width
                                                    drag.maximumY: chartArea.height - threshCrossFloat.height
                                                }
                                            }

                                            Flickable {
                                                x: 4; y: threshCrossTitleBar.height + 2
                                                width: parent.width - 8
                                                height: parent.height - threshCrossTitleBar.height - 6
                                                contentWidth: thCrossCol.width; contentHeight: thCrossCol.height
                                                clip: true; boundsBehavior: Flickable.StopAtBounds
                                                flickableDirection: Flickable.HorizontalAndVerticalFlick

                                                Column {
                                                    id: thCrossCol; spacing: Math.max(2, 4 * threshCrossFloat.contentScale)

                                                    Repeater {
                                                        model: threshCrossFloat.crossingSummary.length || 0
                                                        Column {
                                                            spacing: 2
                                                            property var th: threshCrossFloat.crossingSummary[index]

                                                            // Threshold header row
                                                            Text {
                                                                text: (th ? ((th.thLabel || "Umbral") + " " + th.thValue.toFixed(2)) : "")
                                                                color: th ? th.thColor : "#ef4444"
                                                                font.pixelSize: Math.max(7, 9 * threshCrossFloat.contentScale); font.family: "Consolas"; font.bold: true
                                                            }

                                                            // Per-series rows with individual crossing times as columns
                                                            Repeater {
                                                                model: th ? th.series.length : 0
                                                                Row {
                                                                    spacing: 2 * threshCrossFloat.contentScale
                                                                    property var sr: th.series[index]

                                                                    // Series color + name
                                                                    Rectangle {
                                                                        width: Math.max(4, 6 * threshCrossFloat.contentScale)
                                                                        height: Math.max(4, 6 * threshCrossFloat.contentScale)
                                                                        radius: 2; color: sr ? sr.color : "#888"
                                                                        anchors.verticalCenter: parent.verticalCenter
                                                                    }
                                                                    Text {
                                                                        text: sr ? sr.name : ""
                                                                        color: sr ? sr.color : "#94a3b8"
                                                                        font.pixelSize: Math.max(6, 8 * threshCrossFloat.contentScale); font.family: "Consolas"; font.bold: true
                                                                        width: Math.max(60, 100 * threshCrossFloat.contentScale)
                                                                    }

                                                                    // Time badges for each crossing
                                                                    Repeater {
                                                                        model: sr ? sr.times.length : 0
                                                                        Rectangle {
                                                                            property real t: sr.times[index]
                                                                            width: crossTimeTxt.implicitWidth + 6 * threshCrossFloat.contentScale
                                                                            height: crossTimeTxt.implicitHeight + 2 * threshCrossFloat.contentScale
                                                                            radius: 3; color: (sr ? sr.color : "#888") + "30"
                                                                            anchors.verticalCenter: parent.verticalCenter
                                                                            Text {
                                                                                id: crossTimeTxt; anchors.centerIn: parent
                                                                                text: threshCrossFloat.fmtTime(t)
                                                                                color: sr ? sr.color : "#94a3b8"
                                                                                font.pixelSize: Math.max(6, 7 * threshCrossFloat.contentScale); font.family: "Consolas"
                                                                            }
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            // ── Resize handle ──
                                            Rectangle {
                                                anchors.right: parent.right; anchors.bottom: parent.bottom
                                                width: 12; height: 12; color: "transparent"
                                                Text { anchors.centerIn: parent; text: "⋱"; color: "#ef4444"; font.pixelSize: 10 }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.SizeFDiagCursor
                                                    property real startW; property real startH; property real startMx; property real startMy
                                                    onPressed: function(mouse) { startW = threshCrossFloat.width; startH = threshCrossFloat.height; startMx = mapToItem(chartArea, mouse.x, mouse.y).x; startMy = mapToItem(chartArea, mouse.x, mouse.y).y }
                                                    onPositionChanged: function(mouse) {
                                                        if (!pressed) return
                                                        var pt = mapToItem(chartArea, mouse.x, mouse.y)
                                                        threshCrossFloat.width = Math.max(120, startW + pt.x - startMx)
                                                        threshCrossFloat.height = Math.max(60, startH + pt.y - startMy)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // ── Context Menu (right-click) ──
                                    Menu {
                                        id: chartContextMenu
                                        width: 220

                                        // ── View ──
                                        MenuItem {
                                            text: tr("ctx_view_all")
                                            icon.source: iconSource("fa5s.expand", colors.text || "#e2e8f0", 14)
                                            onTriggered: chartsView.resetView()
                                        }
                                        MenuItem {
                                            text: tr("ctx_auto_y")
                                            icon.source: iconSource("fa5s.arrows-alt-v", colors.text || "#e2e8f0", 14)
                                            onTriggered: {
                                                chartsView.vyMin = chartsView.dyMin
                                                chartsView.vyMax = chartsView.dyMax
                                                chartCanvas.requestPaint()
                                            }
                                        }

                                        MenuSeparator {}

                                        // ── Display toggles ──
                                        MenuItem {
                                            text: chartsView.showGrid ? tr("ctx_hide_grid") : tr("ctx_show_grid")
                                            icon.source: iconSource("fa5s.th", colors.text || "#e2e8f0", 14)
                                            onTriggered: { chartsView.showGrid = !chartsView.showGrid; chartCanvas.requestPaint() }
                                        }
                                        MenuItem {
                                            text: chartsView.showLegend ? tr("ctx_hide_legend") : tr("ctx_show_legend")
                                            icon.source: iconSource("fa5s.list-alt", colors.text || "#e2e8f0", 14)
                                            onTriggered: chartsView.showLegend = !chartsView.showLegend
                                        }
                                        MenuItem {
                                            text: chartsView.showCrosshair ? tr("ctx_hide_crosshair") : tr("ctx_show_crosshair")
                                            icon.source: iconSource("fa5s.crosshairs", colors.text || "#e2e8f0", 14)
                                            onTriggered: chartsView.showCrosshair = !chartsView.showCrosshair
                                        }
                                        MenuItem {
                                            text: chartsView.snapCrosshair ? "Puntero libre" : "Seguir gráfica"
                                            icon.source: iconSource("fa5s.magnet", colors.text || "#e2e8f0", 14)
                                            enabled: chartsView.showCrosshair
                                            onTriggered: chartsView.snapCrosshair = !chartsView.snapCrosshair
                                        }
                                        MenuItem {
                                            text: chartsView.xAxisMode === 0 ? "Eje X → Timestamp" : "Eje X → Segundos"
                                            icon.source: iconSource("fa5s.clock", colors.text || "#e2e8f0", 14)
                                            onTriggered: { chartsView.xAxisMode = chartsView.xAxisMode === 0 ? 1 : 0; chartCanvas.requestPaint() }
                                        }
                                        MenuItem {
                                            text: chartsView.showStatsOverlay ? "Ocultar estadísticas" : "Mostrar estadísticas"
                                            icon.source: iconSource("fa5s.chart-bar", colors.text || "#e2e8f0", 14)
                                            onTriggered: chartsView.showStatsOverlay = !chartsView.showStatsOverlay
                                        }
                                        MenuItem {
                                            text: chartsView.showCycles ? "Ocultar ciclos" : "Ver ciclos"
                                            icon.source: iconSource("fa5s.sync-alt", colors.text || "#e2e8f0", 14)
                                            enabled: chartsView.chartReady
                                            onTriggered: {
                                                chartsView.showCycles = !chartsView.showCycles
                                                if (chartsView.showCycles) chartsView._loadCycles()
                                                else { chartsView.cyclesData = null; chartCanvas.requestPaint() }
                                            }
                                        }

                                        MenuSeparator {}

                                        // ── Advanced Analysis ──
                                        MenuItem {
                                            text: chartsView.showAnomalies ? "✓ " + tr("ctx_detect_anomalies") : tr("ctx_detect_anomalies")
                                            icon.source: iconSource("fa5s.exclamation-triangle", "#ef4444", 14)
                                            enabled: chartsView.chartReady
                                            onTriggered: {
                                                chartsView.showAnomalies = !chartsView.showAnomalies
                                                if (chartsView.showAnomalies) chartsView._loadAnomalies()
                                                else { chartsView.anomalyRanges = []; chartCanvas.requestPaint() }
                                            }
                                        }
                                        MenuItem {
                                            text: chartsView.referenceData ? "✓ " + tr("ctx_load_reference") : tr("ctx_load_reference")
                                            icon.source: iconSource("fa5s.file-alt", "#22c55e", 14)
                                            enabled: chartsView.chartReady
                                            onTriggered: {
                                                if (chartsView.referenceData) {
                                                    chartsView.referenceData = null
                                                    chartCanvas.requestPaint()
                                                } else {
                                                    chartRefCsvDialog.open()
                                                }
                                            }
                                        }
                                        Menu {
                                            title: chartsView.showSegTrend ? "✓ " + tr("ctx_segmented_trend") : tr("ctx_segmented_trend")
                                            icon.source: iconSource("fa5s.wave-square", "#f59e0b", 14)
                                            enabled: chartsView.chartReady
                                            MenuItem {
                                                text: chartsView.showSegTrend ? "Desactivar" : "Activar"
                                                onTriggered: {
                                                    chartsView.showSegTrend = !chartsView.showSegTrend
                                                    if (chartsView.showSegTrend) chartsView._loadSegTrend()
                                                    else { chartsView.segTrendData = []; chartCanvas.requestPaint() }
                                                }
                                            }
                                            MenuSeparator {}
                                            Repeater {
                                                model: [2, 3, 4, 6, 8, 10]
                                                MenuItem {
                                                    required property int modelData
                                                    text: (chartsView.segTrendCount === modelData ? "● " : "  ") + modelData + " " + tr("ctx_segments_count")
                                                    onTriggered: {
                                                        chartsView.segTrendCount = modelData
                                                        if (chartsView.showSegTrend) chartsView._loadSegTrend()
                                                    }
                                                }
                                            }
                                        }
                                        MenuItem {
                                            text: tr("ctx_threshold_table")
                                            icon.source: iconSource("fa5s.table", "#ef4444", 14)
                                            enabled: chartsView.chartReady && chartThresholdsModel.count > 0
                                            onTriggered: {
                                                chartsView._loadThresholdTable()
                                                if (chartsView.thresholdTableData) {
                                                    thresholdTableDialog.tData = chartsView.thresholdTableData
                                                    thresholdTableDialog.tCrossings = chartsView.thresholdTableData.crossings || []
                                                    thresholdTableDialog.tSummary = chartsView.thresholdTableData.summary || []
                                                    thresholdTableDialog.open()
                                                }
                                            }
                                        }
                                        MenuItem {
                                            text: tr("ctx_enhanced_cycles")
                                            icon.source: iconSource("fa5s.chart-area", "#10b981", 14)
                                            enabled: chartsView.chartReady
                                            onTriggered: {
                                                chartsView._loadEnhancedCycles()
                                                if (chartsView.enhancedCyclesData) {
                                                    enhancedCyclesDialog.eData = chartsView.enhancedCyclesData
                                                    enhancedCyclesDialog.eCycles = chartsView.enhancedCyclesData.cycles || []
                                                    enhancedCyclesDialog.eDegRate = chartsView.enhancedCyclesData.degradation_rate || 0
                                                    enhancedCyclesDialog.eTrendSlope = chartsView.enhancedCyclesData.trend_slope || 0
                                                    enhancedCyclesDialog.open()
                                                }
                                            }
                                        }

                                        MenuSeparator {}

                                        // ── BMS Charts ──
                                        Menu {
                                            title: chartsView.bmsMode !== "" ? "✓ Gráficas BMS" : "Gráficas BMS"
                                            icon.source: iconSource("fa5s.battery-three-quarters", "#10b981", 14)
                                            enabled: chartsView.chartReady

                                            MenuItem {
                                                text: "✖  Restaurar gráfica original"
                                                enabled: chartsView.bmsMode !== ""
                                                onTriggered: chartsView.exitBmsMode()
                                            }
                                            Menu {
                                                title: "Estilo de gráfica"
                                                enabled: chartsView.bmsMode !== ""
                                                MenuItem {
                                                    text: (chartsView.bmsChartStyle === "" ? "● " : "  ") + "Por defecto"
                                                    onTriggered: { chartsView.bmsChartStyle = ""; chartCanvas.requestPaint() }
                                                }
                                                MenuItem {
                                                    text: (chartsView.bmsChartStyle === "scatter" ? "● " : "  ") + "Puntos (scatter)"
                                                    onTriggered: { chartsView.bmsChartStyle = "scatter"; chartCanvas.requestPaint() }
                                                }
                                                MenuItem {
                                                    text: (chartsView.bmsChartStyle === "line" ? "● " : "  ") + "Línea"
                                                    onTriggered: { chartsView.bmsChartStyle = "line"; chartCanvas.requestPaint() }
                                                }
                                                MenuItem {
                                                    text: (chartsView.bmsChartStyle === "step" ? "● " : "  ") + "Escalón (step)"
                                                    onTriggered: { chartsView.bmsChartStyle = "step"; chartCanvas.requestPaint() }
                                                }
                                            }
                                            MenuSeparator {}
                                            MenuItem {
                                                text: (chartsView.bmsMode === "sohr_time" ? "● " : "  ") + "SOH R vs Tiempo"
                                                onTriggered: chartsView.enterBmsMode("sohr_time", -1)
                                            }
                                            MenuItem {
                                                text: (chartsView.bmsMode === "sohr_cycles" ? "● " : "  ") + "SOH R vs Ciclos"
                                                onTriggered: chartsView.enterBmsMode("sohr_cycles", -1)
                                            }
                                            MenuSeparator {}
                                            MenuItem {
                                                text: (chartsView.bmsMode === "soh_summary_time" ? "● " : "  ") + "SOH R & SOH C vs Tiempo"
                                                onTriggered: chartsView.enterBmsMode("soh_summary_time", -1)
                                            }
                                            MenuItem {
                                                text: (chartsView.bmsMode === "soh_summary_cycles" ? "● " : "  ") + "SOH R & SOH C vs Ciclos"
                                                onTriggered: chartsView.enterBmsMode("soh_summary_cycles", -1)
                                            }
                                            MenuSeparator {}
                                            Menu {
                                                title: "EOC / EOD" + (chartsView.bmsLogType === "com15" ? "  (no disponible)" : "")
                                                enabled: chartsView.bmsLogType !== "com15"
                                                Menu {
                                                    title: "Celdas 1-8"
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_eod_time" && chartsView.bmsGroup === 0 ? "● " : "  ") + "EOC & EOD vs Tiempo"; onTriggered: chartsView.enterBmsMode("eoc_eod_time", 0) }
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_eod_cycle" && chartsView.bmsGroup === 0 ? "● " : "  ") + "EOC & EOD vs Ciclo"; onTriggered: chartsView.enterBmsMode("eoc_eod_cycle", 0) }
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_soc_time" && chartsView.bmsGroup === 0 ? "● " : "  ") + "SOC vs Tiempo"; onTriggered: chartsView.enterBmsMode("eoc_soc_time", 0) }
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_soc_cycle" && chartsView.bmsGroup === 0 ? "● " : "  ") + "SOC vs Ciclo"; onTriggered: chartsView.enterBmsMode("eoc_soc_cycle", 0) }
                                                }
                                                Menu {
                                                    title: "Celdas 9-16"
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_eod_time" && chartsView.bmsGroup === 1 ? "● " : "  ") + "EOC & EOD vs Tiempo"; onTriggered: chartsView.enterBmsMode("eoc_eod_time", 1) }
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_eod_cycle" && chartsView.bmsGroup === 1 ? "● " : "  ") + "EOC & EOD vs Ciclo"; onTriggered: chartsView.enterBmsMode("eoc_eod_cycle", 1) }
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_soc_time" && chartsView.bmsGroup === 1 ? "● " : "  ") + "SOC vs Tiempo"; onTriggered: chartsView.enterBmsMode("eoc_soc_time", 1) }
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_soc_cycle" && chartsView.bmsGroup === 1 ? "● " : "  ") + "SOC vs Ciclo"; onTriggered: chartsView.enterBmsMode("eoc_soc_cycle", 1) }
                                                }
                                                Menu {
                                                    title: "Celdas 17-24"
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_eod_time" && chartsView.bmsGroup === 2 ? "● " : "  ") + "EOC & EOD vs Tiempo"; onTriggered: chartsView.enterBmsMode("eoc_eod_time", 2) }
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_eod_cycle" && chartsView.bmsGroup === 2 ? "● " : "  ") + "EOC & EOD vs Ciclo"; onTriggered: chartsView.enterBmsMode("eoc_eod_cycle", 2) }
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_soc_time" && chartsView.bmsGroup === 2 ? "● " : "  ") + "SOC vs Tiempo"; onTriggered: chartsView.enterBmsMode("eoc_soc_time", 2) }
                                                    MenuItem { text: (chartsView.bmsMode === "eoc_soc_cycle" && chartsView.bmsGroup === 2 ? "● " : "  ") + "SOC vs Ciclo"; onTriggered: chartsView.enterBmsMode("eoc_soc_cycle", 2) }
                                                }
                                            }
                                            MenuSeparator {}
                                            MenuItem {
                                                text: (chartsView.bmsMode === "balance_timeline" ? "● " : "  ") + "Estado de Balanceo" + (chartsView.bmsLogType === "com15" ? "  (no disponible)" : "")
                                                enabled: chartsView.bmsLogType !== "com15"
                                                onTriggered: chartsView.enterBmsMode("balance_timeline", -1)
                                            }
                                            MenuSeparator {}
                                            Menu {
                                                title: "Impedancia (R0)"
                                                Menu {
                                                    title: "Celdas 1-8"
                                                    MenuItem { text: (chartsView.bmsMode === "r0_time" && chartsView.bmsGroup === 0 ? "● " : "  ") + "R0 vs Tiempo"; onTriggered: chartsView.enterBmsMode("r0_time", 0) }
                                                    MenuItem { text: (chartsView.bmsMode === "r0_cycles" && chartsView.bmsGroup === 0 ? "● " : "  ") + "R0 vs Ciclos"; onTriggered: chartsView.enterBmsMode("r0_cycles", 0) }
                                                }
                                                Menu {
                                                    title: "Celdas 9-16"
                                                    MenuItem { text: (chartsView.bmsMode === "r0_time" && chartsView.bmsGroup === 1 ? "● " : "  ") + "R0 vs Tiempo"; onTriggered: chartsView.enterBmsMode("r0_time", 1) }
                                                    MenuItem { text: (chartsView.bmsMode === "r0_cycles" && chartsView.bmsGroup === 1 ? "● " : "  ") + "R0 vs Ciclos"; onTriggered: chartsView.enterBmsMode("r0_cycles", 1) }
                                                }
                                                Menu {
                                                    title: "Celdas 17-24"
                                                    MenuItem { text: (chartsView.bmsMode === "r0_time" && chartsView.bmsGroup === 2 ? "● " : "  ") + "R0 vs Tiempo"; onTriggered: chartsView.enterBmsMode("r0_time", 2) }
                                                    MenuItem { text: (chartsView.bmsMode === "r0_cycles" && chartsView.bmsGroup === 2 ? "● " : "  ") + "R0 vs Ciclos"; onTriggered: chartsView.enterBmsMode("r0_cycles", 2) }
                                                }
                                            }
                                            Menu {
                                                title: "VOC (Tensión en Reposo)" + (chartsView.bmsLogType === "com15" ? "  (no disponible)" : "")
                                                enabled: chartsView.bmsLogType !== "com15"
                                                Menu {
                                                    title: "Celdas 1-8"
                                                    MenuItem { text: (chartsView.bmsMode === "voc_time" && chartsView.bmsGroup === 0 ? "● " : "  ") + "VOC vs Tiempo"; onTriggered: chartsView.enterBmsMode("voc_time", 0) }
                                                    MenuItem { text: (chartsView.bmsMode === "voc_cycles" && chartsView.bmsGroup === 0 ? "● " : "  ") + "VOC vs Ciclos"; onTriggered: chartsView.enterBmsMode("voc_cycles", 0) }
                                                }
                                                Menu {
                                                    title: "Celdas 9-16"
                                                    MenuItem { text: (chartsView.bmsMode === "voc_time" && chartsView.bmsGroup === 1 ? "● " : "  ") + "VOC vs Tiempo"; onTriggered: chartsView.enterBmsMode("voc_time", 1) }
                                                    MenuItem { text: (chartsView.bmsMode === "voc_cycles" && chartsView.bmsGroup === 1 ? "● " : "  ") + "VOC vs Ciclos"; onTriggered: chartsView.enterBmsMode("voc_cycles", 1) }
                                                }
                                                Menu {
                                                    title: "Celdas 17-24"
                                                    MenuItem { text: (chartsView.bmsMode === "voc_time" && chartsView.bmsGroup === 2 ? "● " : "  ") + "VOC vs Tiempo"; onTriggered: chartsView.enterBmsMode("voc_time", 2) }
                                                    MenuItem { text: (chartsView.bmsMode === "voc_cycles" && chartsView.bmsGroup === 2 ? "● " : "  ") + "VOC vs Ciclos"; onTriggered: chartsView.enterBmsMode("voc_cycles", 2) }
                                                }
                                            }
                                            Menu {
                                                title: "Capacidad (Q)"
                                                Menu {
                                                    title: "Celdas 1-8"
                                                    MenuItem { text: (chartsView.bmsMode === "q_time" && chartsView.bmsGroup === 0 ? "● " : "  ") + "Q vs Tiempo"; onTriggered: chartsView.enterBmsMode("q_time", 0) }
                                                    MenuItem { text: (chartsView.bmsMode === "q_cycles" && chartsView.bmsGroup === 0 ? "● " : "  ") + "Q vs Ciclos"; onTriggered: chartsView.enterBmsMode("q_cycles", 0) }
                                                }
                                                Menu {
                                                    title: "Celdas 9-16"
                                                    MenuItem { text: (chartsView.bmsMode === "q_time" && chartsView.bmsGroup === 1 ? "● " : "  ") + "Q vs Tiempo"; onTriggered: chartsView.enterBmsMode("q_time", 1) }
                                                    MenuItem { text: (chartsView.bmsMode === "q_cycles" && chartsView.bmsGroup === 1 ? "● " : "  ") + "Q vs Ciclos"; onTriggered: chartsView.enterBmsMode("q_cycles", 1) }
                                                }
                                                Menu {
                                                    title: "Celdas 17-24"
                                                    MenuItem { text: (chartsView.bmsMode === "q_time" && chartsView.bmsGroup === 2 ? "● " : "  ") + "Q vs Tiempo"; onTriggered: chartsView.enterBmsMode("q_time", 2) }
                                                    MenuItem { text: (chartsView.bmsMode === "q_cycles" && chartsView.bmsGroup === 2 ? "● " : "  ") + "Q vs Ciclos"; onTriggered: chartsView.enterBmsMode("q_cycles", 2) }
                                                }
                                            }

                                            // ── COM15-only: firmware-reported R and C, balance histograms ──
                                            MenuSeparator { visible: chartsView.bmsLogType === "com15" }
                                            Menu {
                                                title: "Resistencia (R) filtrada"
                                                visible: chartsView.bmsLogType === "com15"
                                                Menu {
                                                    title: "Celdas 1-8"
                                                    MenuItem { text: (chartsView.bmsMode === "r_time" && chartsView.bmsGroup === 0 ? "● " : "  ") + "R vs Tiempo"; onTriggered: chartsView.enterBmsMode("r_time", 0) }
                                                    MenuItem { text: (chartsView.bmsMode === "r_cycles" && chartsView.bmsGroup === 0 ? "● " : "  ") + "R vs Ciclos"; onTriggered: chartsView.enterBmsMode("r_cycles", 0) }
                                                }
                                                Menu {
                                                    title: "Celdas 9-16"
                                                    MenuItem { text: (chartsView.bmsMode === "r_time" && chartsView.bmsGroup === 1 ? "● " : "  ") + "R vs Tiempo"; onTriggered: chartsView.enterBmsMode("r_time", 1) }
                                                    MenuItem { text: (chartsView.bmsMode === "r_cycles" && chartsView.bmsGroup === 1 ? "● " : "  ") + "R vs Ciclos"; onTriggered: chartsView.enterBmsMode("r_cycles", 1) }
                                                }
                                                Menu {
                                                    title: "Celdas 17-24"
                                                    MenuItem { text: (chartsView.bmsMode === "r_time" && chartsView.bmsGroup === 2 ? "● " : "  ") + "R vs Tiempo"; onTriggered: chartsView.enterBmsMode("r_time", 2) }
                                                    MenuItem { text: (chartsView.bmsMode === "r_cycles" && chartsView.bmsGroup === 2 ? "● " : "  ") + "R vs Ciclos"; onTriggered: chartsView.enterBmsMode("r_cycles", 2) }
                                                }
                                            }
                                            Menu {
                                                title: "Capacidad (C) filtrada"
                                                visible: chartsView.bmsLogType === "com15"
                                                Menu {
                                                    title: "Celdas 1-8"
                                                    MenuItem { text: (chartsView.bmsMode === "c_time" && chartsView.bmsGroup === 0 ? "● " : "  ") + "C vs Tiempo"; onTriggered: chartsView.enterBmsMode("c_time", 0) }
                                                    MenuItem { text: (chartsView.bmsMode === "c_cycles" && chartsView.bmsGroup === 0 ? "● " : "  ") + "C vs Ciclos"; onTriggered: chartsView.enterBmsMode("c_cycles", 0) }
                                                }
                                                Menu {
                                                    title: "Celdas 9-16"
                                                    MenuItem { text: (chartsView.bmsMode === "c_time" && chartsView.bmsGroup === 1 ? "● " : "  ") + "C vs Tiempo"; onTriggered: chartsView.enterBmsMode("c_time", 1) }
                                                    MenuItem { text: (chartsView.bmsMode === "c_cycles" && chartsView.bmsGroup === 1 ? "● " : "  ") + "C vs Ciclos"; onTriggered: chartsView.enterBmsMode("c_cycles", 1) }
                                                }
                                                Menu {
                                                    title: "Celdas 17-24"
                                                    MenuItem { text: (chartsView.bmsMode === "c_time" && chartsView.bmsGroup === 2 ? "● " : "  ") + "C vs Tiempo"; onTriggered: chartsView.enterBmsMode("c_time", 2) }
                                                    MenuItem { text: (chartsView.bmsMode === "c_cycles" && chartsView.bmsGroup === 2 ? "● " : "  ") + "C vs Ciclos"; onTriggered: chartsView.enterBmsMode("c_cycles", 2) }
                                                }
                                            }
                                            MenuItem {
                                                text: (chartsView.bmsMode === "c2c_hist" ? "● " : "  ") + "Histograma C2C por celda"
                                                visible: chartsView.bmsLogType === "com15"
                                                onTriggered: chartsView.enterBmsMode("c2c_hist", -1)
                                            }
                                            MenuItem {
                                                text: (chartsView.bmsMode === "p2c_hist" ? "● " : "  ") + "Histograma P2C por celda"
                                                visible: chartsView.bmsLogType === "com15"
                                                onTriggered: chartsView.enterBmsMode("p2c_hist", -1)
                                            }
                                        }

                                        // ── Export ──
                                        Menu {
                                            title: tr("ctx_export_png")
                                            icon.source: iconSource("fa5s.image", colors.text || "#e2e8f0", 14)
                                            Repeater {
                                                model: [1, 2, 3, 4]
                                                MenuItem {
                                                    required property int modelData
                                                    text: modelData + "x (" + Math.round(chartCanvas.width * modelData) + "×" + Math.round(chartCanvas.height * modelData) + ")"
                                                    onTriggered: {
                                                        chart1553PngScale = modelData
                                                        chart1553Canvas = chartCanvas
                                                        chart1553PngDialog.open()
                                                    }
                                                }
                                            }
                                        }
                                        MenuItem {
                                            text: tr("ctx_export_csv")
                                            icon.source: iconSource("fa5s.file-csv", colors.text || "#e2e8f0", 14)
                                            onTriggered: chart1553CsvDialog.open()
                                        }
                                        MenuItem {
                                            text: "Exportar todo decodificado (CSV)"
                                            icon.source: iconSource("fa5s.database", colors.text || "#e2e8f0", 14)
                                            onTriggered: {
                                                contextMenuGraphId = panel.graphId
                                                saveAllCsvDialog.open()
                                            }
                                        }
                                        MenuItem {
                                            text: tr("ctx_export_visible_csv")
                                            icon.source: iconSource("fa5s.crop", colors.text || "#e2e8f0", 14)
                                            enabled: chartsView.chartReady && chartsView.vxMin !== chartsView.dxMin
                                            onTriggered: chartVisibleCsvDialog.open()
                                        }
                                        MenuItem {
                                            text: tr("ctx_html_report")
                                            icon.source: iconSource("fa5s.file-code", "#f59e0b", 14)
                                            enabled: chartsView.chartReady
                                            onTriggered: chartHtmlReportDialog.open()
                                        }

                                        MenuSeparator {}

                                        MenuItem {
                                            text: "Resumen todos los parámetros"
                                            icon.source: iconSource("fa5s.table", colors.text || "#e2e8f0", 14)
                                            onTriggered: {
                                                allStatsDialog.loadStats(panel.graphId)
                                                allStatsDialog.open()
                                            }
                                        }

                                        MenuSeparator {}

                                        // ── Annotations ──
                                        MenuItem {
                                            text: tr("canvas_add_threshold")
                                            icon.source: iconSource("fa5s.minus", "#ef4444", 14)
                                            onTriggered: chartsView.addCanvasThreshold()
                                        }
                                        MenuItem {
                                            text: tr("canvas_add_marker")
                                            icon.source: iconSource("fa5s.map-pin", colors.text || "#e2e8f0", 14)
                                            onTriggered: chartsView.addCanvasMarker()
                                        }
                                        MenuItem {
                                            text: tr("canvas_clear_annotations")
                                            icon.source: iconSource("fa5s.eraser", colors.text || "#e2e8f0", 14)
                                            enabled: chartThresholdsModel.count > 0 || chartMarkersModel.count > 0
                                            onTriggered: chartsView.clearCanvasAnnotations()
                                        }

                                        MenuSeparator { visible: chartsView.timelineMode !== "" }
                                        MenuItem {
                                            visible: chartsView.timelineMode !== ""
                                            text: "Cerrar timeline"
                                            icon.source: iconSource("fa5s.times-circle", "#ef4444", 14)
                                            onTriggered: chartsView.clearTimeline()
                                        }

                                        property var _grabResult: null
                                    }
                                }
                            }
                        }

                        // ── TAB 3: Battery Heatmap ──
                        Item {
                            id: batHeatmapView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: bus1553Container.currentTab === 3

                            property string heatField: "Voltage"
                            property var heatData: null
                            property var fieldOptions: ["Voltage", "Current", "Temperature", "SoC", "SOHC", "SOHR"]

                            function loadHeatmap() {
                                if (!graphManager || panel.graphId === "") return
                                heatData = graphManager.getBatHeatmapData(panel.graphId, heatField, 150)
                                heatmapCanvas.requestPaint()
                            }

                            onVisibleChanged: {
                                if (visible && !heatData) loadHeatmap()
                            }

                            Connections {
                                target: chartsView
                                function onVxMinChanged() { if (bus1553Container.syncZoom) heatmapCanvas.requestPaint() }
                                function onVxMaxChanged() { if (bus1553Container.syncZoom) heatmapCanvas.requestPaint() }
                            }

                            // ── Field selector bar ──
                            Rectangle {
                                id: heatToolbar
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                height: 40; radius: 4
                                color: colors.surface || "#282840"

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8

                                    Image {
                                        source: iconSource("fa5s.th", colors.accent || "#06b6d4", 14)
                                        sourceSize: Qt.size(14, 14); smooth: true
                                    }
                                    Text {
                                        text: "Battery Heatmap"
                                        color: colors.text || "#e2e8f0"
                                        font.pixelSize: 14; font.bold: true
                                    }

                                    Item { Layout.preferredWidth: 12 }

                                    Repeater {
                                        model: batHeatmapView.fieldOptions
                                        Rectangle {
                                            required property string modelData
                                            required property int index
                                            width: hfLbl.implicitWidth + 16; height: 26; radius: 6
                                            color: batHeatmapView.heatField === modelData
                                                ? (colors.accent || "#06b6d4") + "30"
                                                : hfMA.containsMouse ? (colors.hover || "#334155") : "transparent"
                                            border.color: batHeatmapView.heatField === modelData ? (colors.accent || "#06b6d4") : "transparent"
                                            border.width: 1

                                            Text {
                                                id: hfLbl; anchors.centerIn: parent
                                                text: modelData
                                                color: batHeatmapView.heatField === modelData ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
                                                font.pixelSize: 11; font.bold: batHeatmapView.heatField === modelData
                                            }
                                            MouseArea {
                                                id: hfMA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: { batHeatmapView.heatField = modelData; batHeatmapView.loadHeatmap() }
                                            }
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    // Info label
                                    Text {
                                        visible: batHeatmapView.heatData && batHeatmapView.heatData.times
                                        text: batHeatmapView.heatData ? (batHeatmapView.heatData.times.length + " muestras × 24 baterías") : ""
                                        color: colors.textSecondary || "#94a3b8"
                                        font.pixelSize: 10; font.family: "Consolas"
                                    }

                                    Item { Layout.preferredWidth: 8 }

                                    // Zoom sync toggle
                                    Rectangle {
                                        width: syncLbl.implicitWidth + 20; height: 26; radius: 6
                                        color: bus1553Container.syncZoom
                                            ? (colors.accent || "#06b6d4") + "30"
                                            : syncMA.containsMouse ? (colors.hover || "#334155") : "transparent"
                                        border.color: bus1553Container.syncZoom ? (colors.accent || "#06b6d4") : (colors.border || "#334155")
                                        border.width: 1
                                        Text {
                                            id: syncLbl; anchors.centerIn: parent
                                            text: "Sync Zoom"
                                            color: bus1553Container.syncZoom ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
                                            font.pixelSize: 10; font.bold: bus1553Container.syncZoom
                                        }
                                        MouseArea {
                                            id: syncMA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                bus1553Container.syncZoom = !bus1553Container.syncZoom
                                                heatmapCanvas.requestPaint()
                                            }
                                        }
                                    }
                                }
                            }

                            // ── Heatmap Canvas ──
                            Canvas {
                                id: heatmapCanvas
                                anchors.left: parent.left; anchors.right: parent.right
                                anchors.top: heatToolbar.bottom; anchors.topMargin: 4
                                anchors.bottom: parent.bottom
                                renderTarget: Canvas.Image
                                renderStrategy: Canvas.Cooperative

                                onPaint: {
                                    var ctx = getContext("2d")
                                    var w = width, h = height
                                    ctx.clearRect(0, 0, w, h)

                                    var d = batHeatmapView.heatData
                                    if (!d || !d.times || d.times.length === 0 || d.modules === 0) {
                                        ctx.fillStyle = colors.textSecondary || "#94a3b8"
                                        ctx.font = "14px sans-serif"
                                        ctx.textAlign = "center"
                                        ctx.fillText("Sin datos de batería", w/2, h/2)
                                        return
                                    }

                                    var nCols = d.times.length
                                    var nRows = d.modules  // 24
                                    var vmin = d.vmin
                                    var vmax = d.vmax
                                    var vrange = vmax - vmin || 1

                                    // Zoom sync: filter columns to chart viewport
                                    var colStart = 0, colEnd = nCols - 1
                                    if (bus1553Container.syncZoom && chartsView.chartReady) {
                                        var syncXMin = chartsView.vxMin
                                        var syncXMax = chartsView.vxMax
                                        // Binary search for start
                                        var lo = 0, hi = nCols - 1
                                        while (lo < hi) { var m = (lo + hi) >> 1; if (d.times[m] < syncXMin) lo = m + 1; else hi = m }
                                        colStart = Math.max(0, lo - 1)
                                        lo = colStart; hi = nCols - 1
                                        while (lo < hi) { var m2 = (lo + hi + 1) >> 1; if (d.times[m2] > syncXMax) hi = m2 - 1; else lo = m2 }
                                        colEnd = Math.min(nCols - 1, hi + 1)
                                    }
                                    var visCols = colEnd - colStart + 1
                                    if (visCols < 1) visCols = 1

                                    // Layout: margins for labels
                                    var leftM = 50, topM = 10, rightM = 60, bottomM = 30
                                    var plotW = w - leftM - rightM
                                    var plotH = h - topM - bottomM
                                    var cellW = plotW / visCols
                                    var cellH = plotH / nRows

                                    // Draw cells
                                    for (var r = 0; r < nRows; r++) {
                                        for (var c = colStart; c <= colEnd; c++) {
                                            var val = d.data[r][c]
                                            var norm = (val - vmin) / vrange
                                            norm = Math.max(0, Math.min(1, norm))
                                            ctx.fillStyle = heatColor(norm)
                                            ctx.fillRect(leftM + (c - colStart) * cellW, topM + r * cellH, Math.ceil(cellW) + 1, Math.ceil(cellH) + 1)
                                        }
                                    }

                                    // Y-axis labels (module numbers)
                                    ctx.fillStyle = colors.textSecondary || "#94a3b8"
                                    ctx.font = "9px Consolas"
                                    ctx.textAlign = "right"
                                    ctx.textBaseline = "middle"
                                    for (var r2 = 0; r2 < nRows; r2++) {
                                        if (r2 % 2 === 0 || cellH >= 12)
                                            ctx.fillText("B" + (r2 + 1), leftM - 4, topM + r2 * cellH + cellH / 2)
                                    }

                                    // X-axis labels (time, sparse)
                                    ctx.textAlign = "center"
                                    ctx.textBaseline = "top"
                                    var xLabels = Math.max(1, Math.floor(plotW / 60))
                                    var xStep2 = Math.max(1, Math.floor(visCols / xLabels))
                                    for (var c2 = colStart; c2 <= colEnd; c2 += xStep2) {
                                        var t = d.times[c2]
                                        var tMin = Math.floor(t / 60)
                                        var tSec = Math.floor(t % 60)
                                        ctx.fillText(tMin + ":" + (tSec < 10 ? "0" : "") + tSec, leftM + (c2 - colStart) * cellW + cellW / 2, topM + plotH + 4)
                                    }

                                    // Color bar legend
                                    var barX = w - rightM + 10, barW = 14, barH = plotH
                                    for (var bi = 0; bi < barH; bi++) {
                                        var bn = 1 - bi / barH
                                        ctx.fillStyle = heatColor(bn)
                                        ctx.fillRect(barX, topM + bi, barW, 2)
                                    }
                                    ctx.fillStyle = colors.text || "#e2e8f0"
                                    ctx.font = "9px Consolas"
                                    ctx.textAlign = "left"
                                    ctx.textBaseline = "top"
                                    ctx.fillText(vmax.toFixed(1), barX + barW + 3, topM)
                                    ctx.textBaseline = "bottom"
                                    ctx.fillText(vmin.toFixed(1), barX + barW + 3, topM + barH)
                                    ctx.textBaseline = "middle"
                                    var midV = ((vmax + vmin) / 2).toFixed(1)
                                    ctx.fillText(midV, barX + barW + 3, topM + barH / 2)
                                    // Unit label
                                    ctx.fillStyle = colors.accent || "#06b6d4"
                                    ctx.font = "bold 10px Consolas"
                                    ctx.textBaseline = "bottom"
                                    ctx.fillText(d.unit || "", barX + barW / 2, topM - 2)
                                }

                                // Color mapping: blue→cyan→green→yellow→red
                                function heatColor(norm) {
                                    var r, g, b
                                    if (norm < 0.25) {
                                        var t = norm / 0.25
                                        r = 0; g = Math.round(t * 200); b = Math.round(180 + t * 75)
                                    } else if (norm < 0.5) {
                                        var t2 = (norm - 0.25) / 0.25
                                        r = 0; g = Math.round(200 + t2 * 55); b = Math.round(255 - t2 * 255)
                                    } else if (norm < 0.75) {
                                        var t3 = (norm - 0.5) / 0.25
                                        r = Math.round(t3 * 255); g = 255; b = 0
                                    } else {
                                        var t4 = (norm - 0.75) / 0.25
                                        r = 255; g = Math.round(255 - t4 * 200); b = 0
                                    }
                                    return "rgb(" + r + "," + g + "," + b + ")"
                                }
                            }

                            // ── Tooltip on hover ──
                            MouseArea {
                                id: heatHoverArea
                                anchors.fill: heatmapCanvas
                                hoverEnabled: true
                                property string tipText: ""

                                onPositionChanged: function(mouse) {
                                    var d = batHeatmapView.heatData
                                    if (!d || !d.times || d.times.length === 0) { heatTooltip.visible = false; return }

                                    var nCols = d.times.length
                                    var nRows = d.modules
                                    // Compute visible range (same as onPaint)
                                    var colStart = 0, colEnd = nCols - 1
                                    if (bus1553Container.syncZoom && chartsView.chartReady) {
                                        var sxMin = chartsView.vxMin, sxMax = chartsView.vxMax
                                        var lo = 0, hi = nCols - 1
                                        while (lo < hi) { var m = (lo + hi) >> 1; if (d.times[m] < sxMin) lo = m + 1; else hi = m }
                                        colStart = Math.max(0, lo - 1)
                                        lo = colStart; hi = nCols - 1
                                        while (lo < hi) { var m2 = (lo + hi + 1) >> 1; if (d.times[m2] > sxMax) hi = m2 - 1; else lo = m2 }
                                        colEnd = Math.min(nCols - 1, hi + 1)
                                    }
                                    var visCols = Math.max(1, colEnd - colStart + 1)
                                    var leftM = 50, topM = 10, rightM = 60, bottomM = 30
                                    var plotW = heatmapCanvas.width - leftM - rightM
                                    var plotH = heatmapCanvas.height - topM - bottomM
                                    var cellW = plotW / visCols
                                    var cellH = plotH / nRows

                                    var col = colStart + Math.floor((mouse.x - leftM) / cellW)
                                    var row = Math.floor((mouse.y - topM) / cellH)

                                    if (col < colStart || col > colEnd || row < 0 || row >= nRows) {
                                        heatTooltip.visible = false
                                        return
                                    }

                                    var val = d.data[row][col]
                                    var t = d.times[col]
                                    var tMin = Math.floor(t / 60)
                                    var tSec = (t % 60).toFixed(1)
                                    tipText = "Batería " + (row + 1) + "\n"
                                            + batHeatmapView.heatField + ": " + val.toFixed(2) + " " + (d.unit || "") + "\n"
                                            + "T: " + tMin + ":" + (tSec < 10 ? "0" : "") + tSec
                                    heatTooltip.x = Math.min(mouse.x + 12, heatmapCanvas.width - heatTooltip.width - 8)
                                    heatTooltip.y = Math.max(4, mouse.y - heatTooltip.height - 8)
                                    heatTooltip.visible = true
                                }

                                onExited: heatTooltip.visible = false
                            }

                            Rectangle {
                                id: heatTooltip
                                visible: false
                                width: heatTipText.implicitWidth + 16
                                height: heatTipText.implicitHeight + 12
                                radius: 6; z: 20
                                color: Qt.rgba(0.05, 0.07, 0.12, 0.92)
                                border.color: colors.accent || "#06b6d4"; border.width: 1
                                parent: heatmapCanvas

                                Text {
                                    id: heatTipText
                                    anchors.centerIn: parent
                                    text: heatHoverArea.tipText
                                    color: colors.text || "#e2e8f0"
                                    font.pixelSize: 11; font.family: "Consolas"
                                }
                            }
                        }

                    }
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  LAYOUT TILE COMPONENT (visual layout picker)
    // ═══════════════════════════════════════════
    Component {
        id: layoutTile

        Rectangle {
            required property var modelData
            required property int index

            property string group: parent ? parent.settingGroup : ""
            property bool active: parent ? (parent.currentValue === modelData.key) : false

            width: 62; height: 48; radius: 8
            color: active ? Qt.rgba(
                       (colors.primary ? parseInt((colors.primary).substring(1,3),16)/255 : 0.486),
                       (colors.primary ? parseInt((colors.primary).substring(3,5),16)/255 : 0.227),
                       (colors.primary ? parseInt((colors.primary).substring(5,7),16)/255 : 0.929),
                       0.25)
                   : (layoutTileArea.containsMouse
                        ? (colors.hover || "#334155")
                        : (colors.background || "#1e1e2e"))
            border.color: active ? (colors.primary || "#7c3aed") : "transparent"
            border.width: active ? 2 : 0

            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on border.width { NumberAnimation { duration: 100 } }

            // Mini layout preview
            Item {
                id: tileContent
                anchors.fill: parent
                anchors.margins: 6

                Repeater {
                    model: modelData.rects
                    Rectangle {
                        required property var modelData
                        x: modelData.rx * tileContent.width
                        y: modelData.ry * tileContent.height
                        width: modelData.rw * tileContent.width
                        height: modelData.rh * tileContent.height
                        radius: 3
                        color: active
                            ? (colors.primary || "#7c3aed")
                            : (colors.textSecondary || "#64748b")
                        opacity: active ? 0.9 : 0.45
                    }
                }
            }

            MouseArea {
                id: layoutTileArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    var g = parent.group
                    var k = parent.modelData.key
                    if (g === "split2") settingsManager.setSplit2Layout(k)
                    else if (g === "split3") settingsManager.setSplit3Layout(k)
                    else if (g === "split4") settingsManager.setSplit4Layout(k)
                }
            }

            ToolTip {
                visible: layoutTileArea.containsMouse
                text: tr(parent.modelData.label)
                delay: 400
            }
        }
    }

    // ═══════════════════════════════════════════
    //  SETTINGS DRAWER
    // ═══════════════════════════════════════════
    Drawer {
        id: settingsDrawer
        width: 440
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

        Flickable {
            anchors.fill: parent
            anchors.margins: 24
            contentHeight: settingsColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
                width: 6
            }

        ColumnLayout {
            id: settingsColumn
            width: parent.width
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

            // ── Graph Layout ──
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12

                Row {
                    spacing: 8
                    Image {
                        source: iconSource("fa5s.th-large", colors.textSecondary || "#94a3b8", 14)
                        sourceSize: Qt.size(14, 14); smooth: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: tr("graph_layout")
                        color: colors.textSecondary || "#94a3b8"
                        font.pixelSize: 12; font.bold: true
                        font.capitalization: Font.AllUppercase
                    }
                }

                // ── 2 Graphs ──
                Text {
                    text: tr("layout_2_graphs")
                    color: colors.text || "#e2e8f0"
                    font.pixelSize: 13; font.bold: true
                }
                Row {
                    spacing: 10
                    Repeater {
                        model: [
                            { key: "side",    label: "layout_side",    rects: [
                                { rx: 0, ry: 0, rw: 0.48, rh: 1 },
                                { rx: 0.52, ry: 0, rw: 0.48, rh: 1 }
                            ]},
                            { key: "stacked", label: "layout_stacked", rects: [
                                { rx: 0, ry: 0, rw: 1, rh: 0.48 },
                                { rx: 0, ry: 0.52, rw: 1, rh: 0.48 }
                            ]}
                        ]
                        delegate: layoutTile
                    }

                    // invisible items to pass context
                    property string settingGroup: "split2"
                    property string currentValue: split2Layout
                }

                // ── 3 Graphs ──
                Text {
                    text: tr("layout_3_graphs")
                    color: colors.text || "#e2e8f0"
                    font.pixelSize: 13; font.bold: true
                }
                Row {
                    spacing: 10
                    Repeater {
                        model: [
                            { key: "2top1bottom", label: "layout_2top1bottom", rects: [
                                { rx: 0, ry: 0, rw: 0.48, rh: 0.48 },
                                { rx: 0.52, ry: 0, rw: 0.48, rh: 0.48 },
                                { rx: 0, ry: 0.52, rw: 1, rh: 0.48 }
                            ]},
                            { key: "1top2bottom", label: "layout_1top2bottom", rects: [
                                { rx: 0, ry: 0, rw: 1, rh: 0.48 },
                                { rx: 0, ry: 0.52, rw: 0.48, rh: 0.48 },
                                { rx: 0.52, ry: 0.52, rw: 0.48, rh: 0.48 }
                            ]},
                            { key: "1left2right", label: "layout_1left2right", rects: [
                                { rx: 0, ry: 0, rw: 0.48, rh: 1 },
                                { rx: 0.52, ry: 0, rw: 0.48, rh: 0.48 },
                                { rx: 0.52, ry: 0.52, rw: 0.48, rh: 0.48 }
                            ]},
                            { key: "2left1right", label: "layout_2left1right", rects: [
                                { rx: 0, ry: 0, rw: 0.48, rh: 0.48 },
                                { rx: 0, ry: 0.52, rw: 0.48, rh: 0.48 },
                                { rx: 0.52, ry: 0, rw: 0.48, rh: 1 }
                            ]},
                            { key: "stacked", label: "layout_3stacked", rects: [
                                { rx: 0, ry: 0, rw: 1, rh: 0.31 },
                                { rx: 0, ry: 0.345, rw: 1, rh: 0.31 },
                                { rx: 0, ry: 0.69, rw: 1, rh: 0.31 }
                            ]}
                        ]
                        delegate: layoutTile
                    }
                    property string settingGroup: "split3"
                    property string currentValue: split3Layout
                }

                // ── 4 Graphs ──
                Text {
                    text: tr("layout_4_graphs")
                    color: colors.text || "#e2e8f0"
                    font.pixelSize: 13; font.bold: true
                }
                Row {
                    spacing: 10
                    Repeater {
                        model: [
                            { key: "grid", label: "layout_grid", rects: [
                                { rx: 0, ry: 0, rw: 0.48, rh: 0.48 },
                                { rx: 0.52, ry: 0, rw: 0.48, rh: 0.48 },
                                { rx: 0, ry: 0.52, rw: 0.48, rh: 0.48 },
                                { rx: 0.52, ry: 0.52, rw: 0.48, rh: 0.48 }
                            ]},
                            { key: "stacked", label: "layout_4stacked", rects: [
                                { rx: 0, ry: 0, rw: 1, rh: 0.235 },
                                { rx: 0, ry: 0.255, rw: 1, rh: 0.235 },
                                { rx: 0, ry: 0.51, rw: 1, rh: 0.235 },
                                { rx: 0, ry: 0.765, rw: 1, rh: 0.235 }
                            ]},
                            { key: "1top3bottom", label: "layout_1top3bottom", rects: [
                                { rx: 0, ry: 0, rw: 1, rh: 0.48 },
                                { rx: 0, ry: 0.52, rw: 0.32, rh: 0.48 },
                                { rx: 0.34, ry: 0.52, rw: 0.32, rh: 0.48 },
                                { rx: 0.68, ry: 0.52, rw: 0.32, rh: 0.48 }
                            ]}
                        ]
                        delegate: layoutTile
                    }
                    property string settingGroup: "split4"
                    property string currentValue: split4Layout
                }
            }

            Item { Layout.fillHeight: true }
        }
        }  // Flickable
    }

    // ═══════════════════════════════════════════
    //  NOTES DRAWER
    // ═══════════════════════════════════════════
    Drawer {
        id: notesDrawer
        width: root.width
        height: root.height
        edge: Qt.LeftEdge

        property var notesList: []
        property int currentNoteIndex: -1
        property string currentFilename: ""
        property string currentContent: ""
        property bool dirty: false
        property bool isNewNote: false
        property string viewMode: "preview"  // "edit", "preview", "split"
        property string fileType: "md"       // "md", "pdf", "excel", "image"
        property int pdfPageCount: 0
        property int pdfCurrentPage: 0
        property string pdfPageSource: ""
        property string imageSource: ""

        function refreshNotes() {
            notesList = notesManager.listNotes()
            if (notesList.length > 0 && currentNoteIndex < 0) {
                openNote(0)
            } else if (notesList.length === 0) {
                currentNoteIndex = -1
                currentFilename = ""
                currentContent = ""
                dirty = false
            }
        }

        function openNote(idx, forceNew) {
            if (dirty && currentFilename) {
                notesManager.saveNote(currentFilename, noteEditArea.text)
            }
            currentNoteIndex = idx
            var note = notesList[idx]
            currentFilename = note.filename
            fileType = note.fileType || "md"
            dirty = false
            isNewNote = forceNew === true

            if (fileType === "md") {
                currentContent = notesManager.readNote(note.filename)
                noteEditArea.text = currentContent
                viewMode = isNewNote ? "split" : "preview"
                updatePreview()
            } else if (fileType === "pdf") {
                pdfPageCount = notesManager.getPdfPageCount(note.filename)
                pdfCurrentPage = 0
                viewMode = "preview"
                pdfPageSource = pdfPageCount > 0 ? notesManager.renderPdfPage(note.filename, 0) : ""
            } else if (fileType === "excel") {
                var html = notesManager.renderExcel(note.filename)
                notePreview.text = notePreview.cssPrefix + html
                viewMode = "preview"
            } else if (fileType === "image") {
                imageSource = notesManager.getFilePath(note.filename)
                viewMode = "preview"
            }
        }

        function loadPdfPage(page) {
            if (page >= 0 && page < pdfPageCount) {
                pdfCurrentPage = page
                pdfPageSource = notesManager.renderPdfPage(currentFilename, page)
            }
        }

        function saveCurrentNote() {
            if (currentFilename) {
                notesManager.saveNote(currentFilename, noteEditArea.text)
                currentContent = noteEditArea.text
                dirty = false
                showToast(tr("note_saved"))
            }
        }

        function updatePreview() {
            if (viewMode !== "edit") {
                var html = notesManager.renderMarkdown(noteEditArea.text || "")
                notePreview.text = html
            }
        }

        onOpened: refreshNotes()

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
            anchors.margins: 0
            spacing: 0

            // ── Header ──
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 56
                color: (colors.background || "#1e1e2e") + "80"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16; anchors.rightMargin: 16
                    spacing: 10

                    Image {
                        source: iconSource("fa5s.sticky-note", colors.accent || "#06b6d4", 22)
                        sourceSize: Qt.size(22, 22); smooth: true
                    }

                    Text {
                        text: tr("notes")
                        color: colors.text || "#e2e8f0"
                        font.pixelSize: 20; font.bold: true
                        Layout.fillWidth: true
                    }

                    // View mode buttons (only for markdown)
                    Row {
                        spacing: 4
                        visible: notesDrawer.fileType === "md"

                        Repeater {
                            model: [
                                { key: "edit", icon: "fa5s.edit", label: "view_edit" },
                                { key: "split", icon: "fa5s.columns", label: "view_split" },
                                { key: "preview", icon: "fa5s.eye", label: "view_preview" }
                            ]

                            Rectangle {
                                required property var modelData
                                required property int index
                                width: vmLabel.implicitWidth + 30; height: 28; radius: 6
                                color: notesDrawer.viewMode === modelData.key
                                       ? (colors.accent || "#06b6d4") + "30"
                                       : vmHover.containsMouse ? (colors.hover || "#334155") : "transparent"
                                border.color: notesDrawer.viewMode === modelData.key ? (colors.accent || "#06b6d4") : "transparent"
                                border.width: notesDrawer.viewMode === modelData.key ? 1 : 0

                                Row {
                                    anchors.centerIn: parent; spacing: 5
                                    Image {
                                        source: iconSource(modelData.icon,
                                                           notesDrawer.viewMode === modelData.key ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8"), 12)
                                        sourceSize: Qt.size(12, 12); smooth: true
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        id: vmLabel
                                        text: tr(modelData.label)
                                        color: notesDrawer.viewMode === modelData.key ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
                                        font.pixelSize: 11; font.bold: notesDrawer.viewMode === modelData.key
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    id: vmHover
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        notesDrawer.viewMode = modelData.key
                                        notesDrawer.updatePreview()
                                    }
                                }
                            }
                        }
                    }

                    // File type badge (for non-md)
                    Rectangle {
                        visible: notesDrawer.fileType !== "md" && notesDrawer.currentFilename !== ""
                        width: ftBadgeLabel.implicitWidth + 16; height: 24; radius: 6
                        color: {
                            switch(notesDrawer.fileType) {
                                case "pdf": return "#ef444425"
                                case "excel": return "#10b98125"
                                case "image": return "#8b5cf625"
                                default: return "transparent"
                            }
                        }
                        Text {
                            id: ftBadgeLabel; anchors.centerIn: parent
                            text: notesDrawer.fileType.toUpperCase()
                            color: {
                                switch(notesDrawer.fileType) {
                                    case "pdf": return "#ef4444"
                                    case "excel": return "#10b981"
                                    case "image": return "#8b5cf6"
                                    default: return colors.textSecondary || "#94a3b8"
                                }
                            }
                            font.pixelSize: 10; font.bold: true; font.family: "Consolas"
                        }
                    }

                    // Save button
                    Rectangle {
                        visible: notesDrawer.fileType === "md"
                        width: saveNoteLabel.implicitWidth + 24; height: 28; radius: 6
                        color: notesDrawer.dirty ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8") + "30"
                        opacity: notesDrawer.dirty ? 1.0 : 0.5

                        Row {
                            anchors.centerIn: parent; spacing: 5
                            Image {
                                source: iconSource("fa5s.save", "#ffffff", 12)
                                sourceSize: Qt.size(12, 12); smooth: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                id: saveNoteLabel
                                text: tr("save_note")
                                color: "#ffffff"
                                font.pixelSize: 11; font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: notesDrawer.saveCurrentNote()
                        }
                    }

                    // Close button
                    Rectangle {
                        width: 32; height: 32; radius: 8
                        color: closeNotesHover.containsMouse ? (colors.hover || "#334155") : "transparent"

                        Image {
                            anchors.centerIn: parent
                            source: iconSource("fa5s.times", colors.text || "#e2e8f0", 14)
                            sourceSize: Qt.size(14, 14); smooth: true
                        }

                        MouseArea {
                            id: closeNotesHover
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (notesDrawer.dirty) notesDrawer.saveCurrentNote()
                                notesDrawer.close()
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: colors.border || "#334155" }

            // ── Body: Tabs on left + Editor/Preview on right ──
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // ── Note Tabs (left panel) ──
                Rectangle {
                    Layout.preferredWidth: 180
                    Layout.fillHeight: true
                    color: (colors.background || "#1e1e2e") + "60"

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 4

                        // New note button
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 6
                            color: newNoteHover.containsMouse ? (colors.accent || "#06b6d4") + "30" : (colors.accent || "#06b6d4") + "15"
                            border.color: (colors.accent || "#06b6d4") + "40"
                            border.width: 1

                            Row {
                                anchors.centerIn: parent; spacing: 6
                                Image {
                                    source: iconSource("fa5s.plus", colors.accent || "#06b6d4", 11)
                                    sourceSize: Qt.size(11, 11); smooth: true
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: tr("new_note")
                                    color: colors.accent || "#06b6d4"
                                    font.pixelSize: 11; font.bold: true
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: newNoteHover
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: newNoteDialog.open()
                            }
                        }

                        // Notes list
                        ListView {
                            id: notesListView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            model: notesDrawer.notesList
                            spacing: 2
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Rectangle {
                                id: noteTab
                                required property var modelData
                                required property int index
                                width: notesListView.width
                                height: 36
                                radius: 6
                                color: index === notesDrawer.currentNoteIndex
                                       ? (colors.accent || "#06b6d4") + "25"
                                       : noteTabHover.containsMouse ? (colors.hover || "#334155") : "transparent"
                                border.color: index === notesDrawer.currentNoteIndex ? (colors.accent || "#06b6d4") + "60" : "transparent"
                                border.width: index === notesDrawer.currentNoteIndex ? 1 : 0

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 4
                                    spacing: 4

                                    Image {
                                        property string noteIco: {
                                            var ft = noteTab.modelData.fileType || "md"
                                            switch(ft) {
                                                case "pdf": return "fa5s.file-pdf"
                                                case "excel": return "fa5s.file-excel"
                                                case "image": return "fa5s.file-image"
                                                default: return "fa5s.file-alt"
                                            }
                                        }
                                        source: iconSource(noteIco,
                                                           index === notesDrawer.currentNoteIndex ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8"), 11)
                                        sourceSize: Qt.size(11, 11); smooth: true
                                    }

                                    Text {
                                        text: noteTab.modelData.name
                                        color: index === notesDrawer.currentNoteIndex ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8")
                                        font.pixelSize: 12
                                        font.bold: index === notesDrawer.currentNoteIndex
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }

                                    // Delete button
                                    Rectangle {
                                        width: 20; height: 20; radius: 4
                                        color: delNoteHover.containsMouse ? (colors.danger || "#ef4444") + "30" : "transparent"
                                        visible: noteTabHover.containsMouse || index === notesDrawer.currentNoteIndex

                                        Image {
                                            anchors.centerIn: parent
                                            source: iconSource("fa5s.trash-alt", colors.danger || "#ef4444", 9)
                                            sourceSize: Qt.size(9, 9); smooth: true
                                        }

                                        MouseArea {
                                            id: delNoteHover
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                deleteNoteDialog.noteFilename = noteTab.modelData.filename
                                                deleteNoteDialog.noteName = noteTab.modelData.name
                                                deleteNoteDialog.open()
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: noteTabHover
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    z: -1
                                    onClicked: notesDrawer.openNote(index)
                                }
                            }
                        }

                        // Empty state
                        Text {
                            visible: notesDrawer.notesList.length === 0
                            text: tr("no_notes")
                            color: colors.textSecondary || "#94a3b8"
                            font.pixelSize: 12; font.italic: true
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            Layout.topMargin: 20
                        }
                    }
                }

                // Vertical separator
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    color: colors.border || "#334155"
                }

                // ── Editor + Preview area ──
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    RowLayout {
                        anchors.fill: parent
                        spacing: 0

                        // ── Editor pane ──
                        Rectangle {
                            Layout.fillHeight: true
                            Layout.fillWidth: notesDrawer.viewMode !== "preview"
                            Layout.preferredWidth: notesDrawer.viewMode === "split" ? parent.width / 2 : parent.width
                            visible: notesDrawer.viewMode !== "preview"
                            color: colors.background || "#1e1e2e"

                            Flickable {
                                id: editorFlickable
                                anchors.fill: parent
                                anchors.margins: 12
                                contentHeight: noteEditArea.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                flickableDirection: Flickable.VerticalFlick

                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                                TextEdit {
                                    id: noteEditArea
                                    width: editorFlickable.width
                                    wrapMode: TextEdit.Wrap
                                    color: colors.text || "#e2e8f0"
                                    selectionColor: (colors.accent || "#06b6d4") + "60"
                                    selectedTextColor: colors.text || "#e2e8f0"
                                    font.pixelSize: 13
                                    font.family: "Consolas"
                                    selectByMouse: true
                                    text: notesDrawer.currentContent

                                    onTextChanged: {
                                        if (text !== notesDrawer.currentContent) {
                                            notesDrawer.dirty = true
                                        }
                                        previewTimer.restart()
                                    }

                                    // Ctrl+S to save
                                    Keys.onPressed: function(event) {
                                        if (event.key === Qt.Key_S && (event.modifiers & Qt.ControlModifier)) {
                                            notesDrawer.saveCurrentNote()
                                            event.accepted = true
                                        }
                                    }
                                }
                            }

                            // Placeholder
                            Text {
                                visible: noteEditArea.text.length === 0 && notesDrawer.currentFilename !== ""
                                text: tr("note_placeholder")
                                color: (colors.textSecondary || "#94a3b8") + "60"
                                font.pixelSize: 13; font.family: "Consolas"; font.italic: true
                                anchors.left: parent.left; anchors.top: parent.top
                                anchors.margins: 16
                            }
                        }

                        // Split separator
                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: colors.border || "#334155"
                            visible: notesDrawer.viewMode === "split"
                        }

                        // ── Preview pane ──
                        Rectangle {
                            Layout.fillHeight: true
                            Layout.fillWidth: notesDrawer.viewMode !== "edit"
                            Layout.preferredWidth: notesDrawer.viewMode === "split" ? parent.width / 2 : parent.width
                            visible: notesDrawer.viewMode !== "edit"
                            color: (colors.background || "#1e1e2e") + "80"

                            // ── Markdown / Excel preview (RichText) ──
                            Flickable {
                                id: previewFlickable
                                anchors.fill: parent
                                anchors.margins: 16
                                contentHeight: notePreview.implicitHeight
                                clip: true
                                visible: notesDrawer.fileType === "md" || notesDrawer.fileType === "excel"
                                boundsBehavior: Flickable.StopAtBounds
                                flickableDirection: Flickable.VerticalFlick

                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }

                                Text {
                                    id: notePreview
                                    width: previewFlickable.width
                                    wrapMode: Text.Wrap
                                    textFormat: Text.RichText
                                    color: colors.text || "#e2e8f0"
                                    font.pixelSize: 14
                                    lineHeight: 1.4

                                    // Style via HTML
                                    property string cssPrefix: "<style>
                                        h1 { font-size: 22px; font-weight: bold; color: " + (colors.text || "#e2e8f0") + "; margin: 8px 0; }
                                        h2 { font-size: 19px; font-weight: bold; color: " + (colors.text || "#e2e8f0") + "; margin: 8px 0; }
                                        h3 { font-size: 16px; font-weight: bold; color: " + (colors.text || "#e2e8f0") + "; margin: 6px 0; }
                                        code { background: " + (colors.surface || "#282840") + "; padding: 1px 4px; border-radius: 3px; font-family: Consolas; color: " + (colors.accent || "#06b6d4") + "; }
                                        pre { background: " + (colors.surface || "#282840") + "; padding: 8px; border-radius: 6px; }
                                        blockquote { border-left: 3px solid " + (colors.accent || "#06b6d4") + "; padding-left: 10px; color: " + (colors.textSecondary || "#94a3b8") + "; }
                                        a { color: " + (colors.accent || "#06b6d4") + "; }
                                        hr { border: 1px solid " + (colors.border || "#334155") + "; }
                                        strong { color: " + (colors.text || "#e2e8f0") + "; }
                                        em { color: " + (colors.textSecondary || "#94a3b8") + "; }
                                        del { color: " + (colors.textSecondary || "#94a3b8") + "; text-decoration: line-through; }
                                        table { border-collapse: collapse; width: 100%; margin: 8px 0; }
                                        th { background: " + (colors.surface || "#282840") + "; color: " + (colors.text || "#e2e8f0") + "; padding: 6px 10px; border: 1px solid " + (colors.border || "#334155") + "; font-weight: bold; font-size: 13px; }
                                        td { padding: 5px 10px; border: 1px solid " + (colors.border || "#334155") + "; color: " + (colors.text || "#e2e8f0") + "; font-size: 13px; }
                                        tr:nth-child(even) { background: " + (colors.surface || "#282840") + "20; }
                                    </style>"

                                    text: cssPrefix
                                }
                            }

                            // ── PDF preview ──
                            Item {
                                anchors.fill: parent
                                visible: notesDrawer.fileType === "pdf"

                                // Page navigation bar
                                Rectangle {
                                    id: pdfNavBar
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                    height: 40; radius: 4
                                    color: colors.surface || "#282840"

                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                        spacing: 8

                                        Image {
                                            source: iconSource("fa5s.file-pdf", "#ef4444", 15)
                                            sourceSize: Qt.size(15, 15); smooth: true
                                        }
                                        Text {
                                            text: "PDF"
                                            color: colors.text || "#e2e8f0"
                                            font.pixelSize: 13; font.bold: true
                                        }

                                        Item { Layout.fillWidth: true }

                                        // First page
                                        Rectangle {
                                            width: 28; height: 28; radius: 6
                                            color: pdfFirstMA.containsMouse ? (colors.hover || "#334155") : "transparent"
                                            Image {
                                                anchors.centerIn: parent
                                                source: iconSource("fa5s.step-backward", notesDrawer.pdfCurrentPage > 0 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 10)
                                                sourceSize: Qt.size(10, 10); smooth: true
                                            }
                                            MouseArea {
                                                id: pdfFirstMA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: notesDrawer.loadPdfPage(0)
                                            }
                                        }
                                        // Prev page
                                        Rectangle {
                                            width: 28; height: 28; radius: 6
                                            color: pdfPrevMA.containsMouse ? (colors.hover || "#334155") : "transparent"
                                            Image {
                                                anchors.centerIn: parent
                                                source: iconSource("fa5s.chevron-left", notesDrawer.pdfCurrentPage > 0 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 12)
                                                sourceSize: Qt.size(12, 12); smooth: true
                                            }
                                            MouseArea {
                                                id: pdfPrevMA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: notesDrawer.loadPdfPage(notesDrawer.pdfCurrentPage - 1)
                                            }
                                        }

                                        Text {
                                            text: (notesDrawer.pdfCurrentPage + 1) + " / " + notesDrawer.pdfPageCount
                                            color: colors.textSecondary || "#94a3b8"
                                            font.pixelSize: 12; font.family: "Consolas"
                                        }

                                        // Next page
                                        Rectangle {
                                            width: 28; height: 28; radius: 6
                                            color: pdfNextMA.containsMouse ? (colors.hover || "#334155") : "transparent"
                                            Image {
                                                anchors.centerIn: parent
                                                source: iconSource("fa5s.chevron-right", notesDrawer.pdfCurrentPage < notesDrawer.pdfPageCount - 1 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 12)
                                                sourceSize: Qt.size(12, 12); smooth: true
                                            }
                                            MouseArea {
                                                id: pdfNextMA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: notesDrawer.loadPdfPage(notesDrawer.pdfCurrentPage + 1)
                                            }
                                        }
                                        // Last page
                                        Rectangle {
                                            width: 28; height: 28; radius: 6
                                            color: pdfLastMA.containsMouse ? (colors.hover || "#334155") : "transparent"
                                            Image {
                                                anchors.centerIn: parent
                                                source: iconSource("fa5s.step-forward", notesDrawer.pdfCurrentPage < notesDrawer.pdfPageCount - 1 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 10)
                                                sourceSize: Qt.size(10, 10); smooth: true
                                            }
                                            MouseArea {
                                                id: pdfLastMA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: notesDrawer.loadPdfPage(notesDrawer.pdfPageCount - 1)
                                            }
                                        }
                                    }
                                }

                                // PDF page image
                                Flickable {
                                    anchors.left: parent.left; anchors.right: parent.right
                                    anchors.top: pdfNavBar.bottom; anchors.topMargin: 4
                                    anchors.bottom: parent.bottom
                                    contentWidth: pdfPageImg.width
                                    contentHeight: pdfPageImg.height
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }
                                    ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded; height: 6 }

                                    Image {
                                        id: pdfPageImg
                                        source: notesDrawer.pdfPageSource
                                        fillMode: Image.PreserveAspectFit
                                        width: parent.parent.width
                                        cache: false
                                    }
                                }

                                // Empty PDF message
                                Text {
                                    anchors.centerIn: parent
                                    visible: notesDrawer.pdfPageCount === 0
                                    text: "No se pudo abrir el PDF"
                                    color: colors.textSecondary || "#94a3b8"
                                    font.pixelSize: 14; font.italic: true
                                }
                            }

                            // ── Image preview ──
                            Flickable {
                                anchors.fill: parent
                                anchors.margins: 8
                                clip: true
                                visible: notesDrawer.fileType === "image"
                                contentWidth: Math.max(noteImage.implicitWidth, width)
                                contentHeight: noteImage.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds

                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 6 }
                                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded; height: 6 }

                                Image {
                                    id: noteImage
                                    source: notesDrawer.imageSource
                                    fillMode: Image.PreserveAspectFit
                                    width: parent.width
                                    cache: false
                                }
                            }
                        }
                    }

                    // No note selected overlay
                    Rectangle {
                        visible: notesDrawer.currentFilename === ""
                        anchors.fill: parent
                        color: colors.background || "#1e1e2e"

                        ColumnLayout {
                            anchors.centerIn: parent; spacing: 12
                            Image {
                                source: iconSource("fa5s.sticky-note", (colors.textSecondary || "#94a3b8") + "40", 48)
                                sourceSize: Qt.size(48, 48); smooth: true
                                Layout.alignment: Qt.AlignHCenter
                            }
                            Text {
                                text: tr("no_notes")
                                color: colors.textSecondary || "#94a3b8"
                                font.pixelSize: 14; font.italic: true
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }
                }
            }
        }

        // Preview update timer (debounce)
        Timer {
            id: previewTimer
            interval: 400
            onTriggered: notesDrawer.updatePreview()
        }
    }

    // ── New Note Dialog ──
    Dialog {
        id: newNoteDialog
        title: tr("new_note")
        anchors.centerIn: parent
        width: 340
        modal: true

        background: Rectangle { color: colors.surface || "#282840"; radius: 12; border.color: colors.border || "#334155"; border.width: 1 }

        ColumnLayout {
            width: parent.width
            spacing: 12

            Text {
                text: tr("note_name")
                color: colors.text || "#e2e8f0"
                font.pixelSize: 13
            }

            TextField {
                id: newNoteNameField
                Layout.fillWidth: true
                placeholderText: tr("note_name")
                color: colors.text || "#e2e8f0"
                font.pixelSize: 14
                background: Rectangle { color: colors.background || "#1e1e2e"; radius: 6; border.color: colors.border || "#334155"; border.width: 1 }

                Keys.onReturnPressed: {
                    if (text.trim()) {
                        notesManager.createNote(text.trim())
                        notesDrawer.refreshNotes()
                        var notes = notesDrawer.notesList
                        for (var i = 0; i < notes.length; i++) {
                            if (notes[i].name === text.trim()) {
                                notesDrawer.openNote(i, true)
                                break
                            }
                        }
                        newNoteNameField.text = ""
                        newNoteDialog.close()
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }

                Rectangle {
                    width: cancelNewLabel.implicitWidth + 20; height: 30; radius: 6
                    color: cancelNewHover.containsMouse ? (colors.hover || "#334155") : "transparent"
                    Text { id: cancelNewLabel; anchors.centerIn: parent; text: tr("cancel"); color: colors.textSecondary || "#94a3b8"; font.pixelSize: 12 }
                    MouseArea { id: cancelNewHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: newNoteDialog.close() }
                }

                Rectangle {
                    width: acceptNewLabel.implicitWidth + 20; height: 30; radius: 6
                    color: (colors.accent || "#06b6d4")
                    Text { id: acceptNewLabel; anchors.centerIn: parent; text: tr("accept"); color: "#ffffff"; font.pixelSize: 12; font.bold: true }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var name = newNoteNameField.text.trim()
                            if (name) {
                                notesManager.createNote(name)
                                notesDrawer.refreshNotes()
                                var notes = notesDrawer.notesList
                                for (var i = 0; i < notes.length; i++) {
                                    if (notes[i].name === name) {
                                        notesDrawer.openNote(i, true)
                                        break
                                    }
                                }
                                newNoteNameField.text = ""
                                newNoteDialog.close()
                            }
                        }
                    }
                }
            }
        }

        onOpened: { newNoteNameField.text = ""; newNoteNameField.forceActiveFocus() }
    }

    // ── Delete Note Confirmation Dialog ──
    Dialog {
        id: deleteNoteDialog
        title: tr("delete_note")
        anchors.centerIn: parent
        width: 340
        modal: true

        property string noteFilename: ""
        property string noteName: ""

        background: Rectangle { color: colors.surface || "#282840"; radius: 12; border.color: colors.border || "#334155"; border.width: 1 }

        ColumnLayout {
            width: parent.width
            spacing: 12

            Text {
                text: tr("confirm_delete_note") + "\n\"" + deleteNoteDialog.noteName + "\""
                color: colors.text || "#e2e8f0"
                font.pixelSize: 14
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }

                Rectangle {
                    width: cancelDelLabel.implicitWidth + 20; height: 30; radius: 6
                    color: cancelDelHover.containsMouse ? (colors.hover || "#334155") : "transparent"
                    Text { id: cancelDelLabel; anchors.centerIn: parent; text: tr("cancel"); color: colors.textSecondary || "#94a3b8"; font.pixelSize: 12 }
                    MouseArea { id: cancelDelHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: deleteNoteDialog.close() }
                }

                Rectangle {
                    width: confirmDelLabel.implicitWidth + 20; height: 30; radius: 6
                    color: colors.danger || "#ef4444"
                    Text { id: confirmDelLabel; anchors.centerIn: parent; text: tr("yes"); color: "#ffffff"; font.pixelSize: 12; font.bold: true }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            notesManager.deleteNote(deleteNoteDialog.noteFilename)
                            if (notesDrawer.currentFilename === deleteNoteDialog.noteFilename) {
                                notesDrawer.currentNoteIndex = -1
                                notesDrawer.currentFilename = ""
                                notesDrawer.currentContent = ""
                                noteEditArea.text = ""
                                notesDrawer.dirty = false
                            }
                            notesDrawer.refreshNotes()
                            deleteNoteDialog.close()
                        }
                    }
                }
            }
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

            // ── Quick-pick from logs folder ──
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: availableFilesModel.count > 0
                Row {
                    spacing: 6
                    Image {
                        source: iconSource("fa5s.folder", colors.textSecondary || "#94a3b8", 12)
                        sourceSize: Qt.size(12, 12); smooth: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: tr("available_logs")
                        color: colors.textSecondary || "#94a3b8"
                        font.pixelSize: 12
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(availableFilesListView.contentHeight + 4, 150)
                    radius: 8
                    color: colors.background || "#1e1e2e"
                    clip: true

                    ListView {
                        id: availableFilesListView
                        anchors.fill: parent
                        anchors.margins: 2
                        model: ListModel { id: availableFilesModel }
                        spacing: 1

                        delegate: Rectangle {
                            width: availableFilesListView.width
                            height: 34
                            radius: 6
                            color: fileItemMouse.containsMouse ? (colors.hover || "#334155") : "transparent"
                            opacity: model.used ? 0.4 : 1.0

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                spacing: 6
                                Image {
                                    source: iconSource("fa5s.file-csv", model.used ? (colors.textSecondary || "#94a3b8") : (colors.accent || "#06b6d4"), 12)
                                    sourceSize: Qt.size(12, 12); smooth: true
                                }
                                Text {
                                    text: model.name
                                    color: colors.text || "#e2e8f0"
                                    font.pixelSize: 12
                                    elide: Text.ElideMiddle
                                    Layout.fillWidth: true
                                }
                                Text {
                                    visible: model.used
                                    text: tr("already_added")
                                    color: colors.textSecondary || "#94a3b8"
                                    font.pixelSize: 10
                                    font.italic: true
                                }
                            }

                            MouseArea {
                                id: fileItemMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    logFileField.text = model.path
                                    // Auto-fill name from filename (without extension)
                                    if (graphNameField.text.trim() === "") {
                                        var fname = model.name
                                        var dotIdx = fname.lastIndexOf(".")
                                        graphNameField.text = dotIdx > 0 ? fname.substring(0, dotIdx) : fname
                                    }
                                    // Check for multi-column
                                    selectedColumns = []
                                    if (graphManager) {
                                        // Skip column selector for 1553 logs
                                        if (graphManager.is1553File(model.path)) {
                                            // 1553 files go straight to analysis view, no column selector
                                        } else {
                                            var cols = graphManager.getLogColumns(model.path)
                                            if (cols.length > 0) {
                                                pendingColumns = cols
                                                columnSelectorModel.clear()
                                                for (var i = 0; i < cols.length; i++) {
                                                    var label = cols[i].name
                                                    if (cols[i].unit) label += " (" + cols[i].unit + ")"
                                                    columnSelectorModel.append({ colIndex: cols[i].index, colName: cols[i].name, colUnit: cols[i].unit, colLabel: label, selected: false })
                                                }
                                                columnSelectorDialog.open()
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        ScrollBar.vertical: ScrollBar {
                            policy: availableFilesListView.contentHeight > availableFilesListView.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                            contentItem: Rectangle { implicitWidth: 4; radius: 2; color: colors.textSecondary || "#94a3b8"; opacity: 0.5 }
                        }
                    }
                }
            }

            // ── Graph name ──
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

        onOpened: {
            // Refresh available log files list
            if (graphManager) {
                availableFilesModel.clear()
                var files = graphManager.getAvailableLogFiles()
                for (var i = 0; i < files.length; i++) {
                    availableFilesModel.append(files[i])
                }
            }
        }

        onAccepted: {
            var name = graphNameField.text.trim()
            var logFile = logFileField.text.trim()
            if (name && logFile) {
                var gid
                if (selectedColumns.length > 1) {
                    gid = graphManager.addGraphWithColumns(name, logFile, JSON.stringify(selectedColumns))
                } else if (selectedColumns.length === 1) {
                    gid = graphManager.addGraphWithColumn(name, logFile, selectedColumns[0])
                } else {
                    gid = graphManager.addGraph(name, logFile)
                }
                setSelection(gid)
            }
            graphNameField.text = ""
            logFileField.text = ""
            selectedColumns = []
        }

        onRejected: {
            graphNameField.text = ""
            logFileField.text = ""
        }
    }

    FileDialog {
        id: fileDialog
        title: tr("select_log")
        nameFilters: ["Log files (*.log *.csv *.txt *.RAW *.raw *.XLS *.xls)", "All files (*)"]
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
            selectedColumns = []
            if (graphManager) {
                // Skip column selector for 1553 logs
                if (graphManager.is1553File(decodedPath)) {
                    // 1553 files go straight to analysis view
                } else {
                    var cols = graphManager.getLogColumns(decodedPath)
                    if (cols.length > 0) {
                        pendingColumns = cols
                        columnSelectorModel.clear()
                        for (var i = 0; i < cols.length; i++) {
                            var label = cols[i].name
                            if (cols[i].unit) label += " (" + cols[i].unit + ")"
                            columnSelectorModel.append({ colIndex: cols[i].index, colName: cols[i].name, colUnit: cols[i].unit, colLabel: label, selected: false })
                        }
                        columnSelectorDialog.open()
                    }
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
        standardButtons: Dialog.Cancel | Dialog.Ok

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
                        color: model.selected ? ((colors.accent || "#06b6d4") + "25") :
                               colMouseArea.containsMouse ? (colors.hover || "#334155") : "transparent"
                        border.color: model.selected ? (colors.accent || "#06b6d4") : "transparent"
                        border.width: model.selected ? 1 : 0
                        Behavior on color { ColorAnimation { duration: 120 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12; anchors.rightMargin: 12
                            spacing: 8

                            // Checkmark icon for selected items
                            Image {
                                visible: model.selected
                                source: iconSource("fa5s.check", colors.accent || "#06b6d4", 14)
                                sourceSize: Qt.size(14, 14); smooth: true
                            }
                            Rectangle {
                                visible: !model.selected
                                width: 14; height: 14; radius: 3
                                color: "transparent"
                                border.color: colors.textSecondary || "#94a3b8"
                                border.width: 1
                            }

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
                            onClicked: function(mouse) {
                                if (mouse.modifiers & Qt.ControlModifier) {
                                    // Ctrl+Click: toggle this column
                                    columnSelectorModel.setProperty(index, "selected", !model.selected)
                                } else {
                                    // Normal click: select only this column
                                    for (var j = 0; j < columnSelectorModel.count; j++) {
                                        columnSelectorModel.setProperty(j, "selected", j === index)
                                    }
                                }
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

        onAccepted: {
            // Collect selected column indices
            var cols = []
            for (var i = 0; i < columnSelectorModel.count; i++) {
                if (columnSelectorModel.get(i).selected) {
                    cols.push(columnSelectorModel.get(i).colIndex)
                }
            }
            selectedColumns = cols
            // Auto-fill name from selected columns
            if (graphNameField.text.trim() === "" || cols.length > 0) {
                var names = []
                for (var j = 0; j < columnSelectorModel.count; j++) {
                    if (columnSelectorModel.get(j).selected) {
                        names.push(columnSelectorModel.get(j).colName)
                    }
                }
                if (names.length > 0) {
                    graphNameField.text = names.join(" + ")
                }
            }
        }

        onRejected: {
            selectedColumns = []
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

    // ── 1553 Chart Export: PNG ──
    FileDialog {
        id: chart1553PngDialog
        title: tr("ctx_export_png")
        fileMode: FileDialog.SaveFile
        nameFilters: ["PNG images (*.png)"]
        currentFolder: graphManager ? ("file:///" + graphManager.logsDirectory()) : ""
        onAccepted: {
            var path = selectedFile.toString()
            if (Qt.platform.os === "windows") path = path.replace("file:///", "")
            else path = path.replace("file://", "")
            path = decodeURIComponent(path)
            if (!path.toLowerCase().endsWith(".png")) path += ".png"
            var s = chart1553PngScale
            var canvas = chart1553Canvas
            if (canvas) {
                canvas.grabToImage(function(result) {
                    if (result) {
                        result.saveToFile(path)
                        toastText.text = tr("saved_ok")
                        toastPopup.open()
                    }
                }, Qt.size(canvas.width * s, canvas.height * s))
            }
        }
    }

    // ── 1553 Chart Export: CSV ──
    FileDialog {
        id: chart1553CsvDialog
        title: tr("ctx_export_csv")
        fileMode: FileDialog.SaveFile
        nameFilters: ["CSV files (*.csv)"]
        currentFolder: graphManager ? ("file:///" + graphManager.logsDirectory()) : ""
        onAccepted: {
            var path = selectedFile.toString()
            if (Qt.platform.os === "windows") path = path.replace("file:///", "")
            else path = path.replace("file://", "")
            path = decodeURIComponent(path)
            if (!path.toLowerCase().endsWith(".csv")) path += ".csv"
            if (graphManager && chartsView.selectedCols.length > 0) {
                var err = graphManager.export1553ChartCsv(
                    panel.graphId,
                    JSON.stringify(chartsView.selectedCols),
                    path
                )
                if (err === "") {
                    toastText.text = tr("saved_ok")
                    toastPopup.open()
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  CHART — EXPORT VISIBLE ZONE CSV
    // ═══════════════════════════════════════════
    FileDialog {
        id: chartVisibleCsvDialog
        title: tr("ctx_export_visible_csv")
        fileMode: FileDialog.SaveFile
        nameFilters: ["CSV files (*.csv)"]
        currentFolder: graphManager ? ("file:///" + graphManager.logsDirectory()) : ""
        onAccepted: {
            var path = selectedFile.toString()
            if (Qt.platform.os === "windows") path = path.replace("file:///", "")
            else path = path.replace("file://", "")
            path = decodeURIComponent(path)
            if (!path.toLowerCase().endsWith(".csv")) path += ".csv"
            if (graphManager && chartsView.selectedCols.length > 0) {
                var err = graphManager.export1553VisibleCsv(
                    panel.graphId, JSON.stringify(chartsView.selectedCols), path,
                    chartsView.vxMin, chartsView.vxMax,
                    chartsView.vyMin, chartsView.vyMax
                )
                if (err === "") { toastText.text = tr("saved_ok"); toastPopup.open() }
                else { toastText.text = "Error: " + err; toastPopup.open() }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  CHART — HTML REPORT DIALOG
    // ═══════════════════════════════════════════
    FileDialog {
        id: chartHtmlReportDialog
        title: tr("ctx_html_report")
        fileMode: FileDialog.SaveFile
        nameFilters: ["HTML files (*.html)"]
        currentFolder: graphManager ? ("file:///" + graphManager.logsDirectory()) : ""
        onAccepted: {
            var path = selectedFile.toString()
            if (Qt.platform.os === "windows") path = path.replace("file:///", "")
            else path = path.replace("file://", "")
            path = decodeURIComponent(path)
            if (!path.toLowerCase().endsWith(".html")) path += ".html"
            if (graphManager && chartsView.selectedCols.length > 0) {
                var err = graphManager.generate1553HtmlReport(
                    panel.graphId, JSON.stringify(chartsView.selectedCols), path
                )
                if (err === "") { toastText.text = "✓ Informe HTML generado"; toastPopup.open() }
                else { toastText.text = "Error: " + err; toastPopup.open() }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  CHART — REFERENCE CSV LOADER
    // ═══════════════════════════════════════════
    FileDialog {
        id: chartRefCsvDialog
        title: tr("ctx_load_reference")
        fileMode: FileDialog.OpenFile
        nameFilters: ["CSV files (*.csv)", "All files (*)"]
        currentFolder: graphManager ? ("file:///" + graphManager.logsDirectory()) : ""
        onAccepted: {
            var path = selectedFile.toString()
            if (Qt.platform.os === "windows") path = path.replace("file:///", "")
            else path = path.replace("file://", "")
            path = decodeURIComponent(path)
            // Load reference CSV: expects 2 columns (x, y) with header
            var xhr = new XMLHttpRequest()
            xhr.open("GET", "file:///" + path.replace(/\\/g, "/"), false)
            xhr.send()
            if (xhr.status === 200 || xhr.status === 0) {
                var lines = xhr.responseText.split("\n")
                var rx = [], ry = []
                var fname = path.split(/[/\\]/).pop()
                for (var i = 0; i < lines.length; i++) {
                    var parts = lines[i].trim().replace(/,/g, ".").split(/[;\t]/)
                    if (parts.length < 2) {
                        parts = lines[i].trim().split(",")
                    }
                    var xv = parseFloat(parts[0])
                    var yv = parseFloat(parts[parts.length > 1 ? 1 : 0])
                    if (!isNaN(xv) && !isNaN(yv)) {
                        rx.push(xv); ry.push(yv)
                    }
                }
                if (rx.length > 1) {
                    chartsView.referenceData = {x: rx, y: ry, name: fname}
                    chartCanvas.requestPaint()
                    toastText.text = "✓ Referencia cargada: " + rx.length + " puntos"
                    toastPopup.open()
                } else {
                    toastText.text = "✗ CSV sin datos válidos (necesita 2 columnas: X;Y)"
                    toastPopup.open()
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  CHART — THRESHOLD CROSSINGS TABLE DIALOG
    // ═══════════════════════════════════════════
    Dialog {
        id: thresholdTableDialog
        title: tr("ctx_threshold_table")
        anchors.centerIn: parent
        width: Math.min(700, root.width * 0.85)
        height: Math.min(500, root.height * 0.8)
        modal: true; padding: 16

        property var tData: null
        property var tCrossings: []
        property var tSummary: []

        background: Rectangle {
            color: colors.surface || "#282840"; radius: 12; border.color: colors.border || "#334155"
        }
        header: Rectangle {
            height: 40; color: "transparent"
            Text { text: "🔴 " + tr("ctx_threshold_table"); color: colors.text || "#e2e8f0"; font.pixelSize: 16; font.bold: true; anchors.centerIn: parent }
        }

        Flickable {
            anchors.fill: parent; clip: true
            contentHeight: thTableCol.height
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: thTableCol
                width: parent.width; spacing: 10

                // Summary
                Text { text: "Resumen por umbral"; color: colors.accent || "#06b6d4"; font.pixelSize: 14; font.bold: true }
                Repeater {
                    model: thresholdTableDialog.tData ? thresholdTableDialog.tSummary.length : 0
                    Rectangle {
                        required property int index
                        property var sm: thresholdTableDialog.tSummary[index]
                        Layout.fillWidth: true; height: 50; radius: 6
                        color: (colors.graphBg || "#0f172a")
                        border.color: colors.border || "#334155"
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 8; spacing: 12
                            Text { text: sm.threshold_label + " = " + sm.threshold_y; color: "#ef4444"; font.pixelSize: 12; font.bold: true }
                            Text { text: "Cruces: " + sm.total_crossings; color: colors.text || "#e2e8f0"; font.pixelSize: 11 }
                            Text { text: "T↑: " + sm.time_above.toFixed(1) + "s"; color: "#f59e0b"; font.pixelSize: 11 }
                            Text { text: "T↓: " + sm.time_below.toFixed(1) + "s"; color: "#3b82f6"; font.pixelSize: 11 }
                            Text { text: "Max exc: " + sm.max_exceedance.toFixed(4); color: "#ef4444"; font.pixelSize: 11 }
                        }
                    }
                }

                // Crossing details
                Text { text: "Detalle de cruces"; color: colors.accent || "#06b6d4"; font.pixelSize: 14; font.bold: true }
                // Header
                Row {
                    spacing: 1
                    Repeater {
                        model: ["Umbral", "Tiempo", "Dir", "Valor"]
                        Rectangle {
                            required property string modelData
                            width: modelData === "Umbral" ? 120 : modelData === "Tiempo" ? 120 : modelData === "Dir" ? 50 : 120
                            height: 24; color: colors.surface || "#282840"
                            Text { anchors.centerIn: parent; text: modelData; color: colors.accent || "#06b6d4"; font.pixelSize: 11; font.bold: true }
                        }
                    }
                }
                Repeater {
                    model: thresholdTableDialog.tData ? Math.min(thresholdTableDialog.tCrossings.length, 100) : 0
                    Row {
                        required property int index
                        property var cr: thresholdTableDialog.tCrossings[index]
                        spacing: 1
                        Rectangle { width: 120; height: 22; color: index % 2 === 0 ? "#1e293b" : "transparent"
                            Text { anchors.centerIn: parent; text: cr.threshold_label + " (" + cr.threshold_y + ")"; color: colors.text || "#e2e8f0"; font.pixelSize: 10 } }
                        Rectangle { width: 120; height: 22; color: index % 2 === 0 ? "#1e293b" : "transparent"
                            Text { anchors.centerIn: parent; text: cr.time.toFixed(3); color: colors.text || "#e2e8f0"; font.pixelSize: 10 } }
                        Rectangle { width: 50; height: 22; color: index % 2 === 0 ? "#1e293b" : "transparent"
                            Text { anchors.centerIn: parent; text: cr.direction === "up" ? "↑" : "↓"; color: cr.direction === "up" ? "#22c55e" : "#ef4444"; font.pixelSize: 14; font.bold: true } }
                        Rectangle { width: 120; height: 22; color: index % 2 === 0 ? "#1e293b" : "transparent"
                            Text { anchors.centerIn: parent; text: cr.value.toFixed(4); color: colors.text || "#e2e8f0"; font.pixelSize: 10 } }
                    }
                }
                Text {
                    visible: thresholdTableDialog.tData && thresholdTableDialog.tCrossings.length > 100
                    text: "... +" + (thresholdTableDialog.tData ? thresholdTableDialog.tCrossings.length - 100 : 0) + " cruces más"
                    color: colors.textSecondary || "#94a3b8"; font.pixelSize: 11
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  CHART — ENHANCED CYCLE ANALYSIS DIALOG
    // ═══════════════════════════════════════════
    Dialog {
        id: enhancedCyclesDialog
        title: tr("ctx_enhanced_cycles")
        anchors.centerIn: parent
        width: Math.min(720, root.width * 0.85)
        height: Math.min(550, root.height * 0.8)
        modal: true; padding: 16

        property var eData: null
        property var eCycles: []
        property real eDegRate: 0
        property real eTrendSlope: 0

        background: Rectangle {
            color: colors.surface || "#282840"; radius: 12; border.color: colors.border || "#334155"
        }
        header: Rectangle {
            height: 40; color: "transparent"
            Text { text: "🔄 " + tr("ctx_enhanced_cycles"); color: colors.text || "#e2e8f0"; font.pixelSize: 16; font.bold: true; anchors.centerIn: parent }
        }

        Flickable {
            anchors.fill: parent; clip: true
            contentHeight: ecCol.height
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: ecCol
                width: parent.width; spacing: 10

                // Degradation summary
                Row {
                    spacing: 16
                    visible: enhancedCyclesDialog.eData !== null
                    Rectangle {
                        width: 200; height: 60; radius: 8
                        color: (colors.graphBg || "#0f172a"); border.color: colors.border || "#334155"
                        Column {
                            anchors.centerIn: parent; spacing: 2
                            Text { text: "Tasa de degradación"; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 10 }
                            Text {
                                text: enhancedCyclesDialog.eData
                                    ? enhancedCyclesDialog.eDegRate.toFixed(4) + " %/ciclo"
                                    : "-"
                                color: enhancedCyclesDialog.eData && enhancedCyclesDialog.eDegRate < -0.1 ? "#ef4444" : "#22c55e"
                                font.pixelSize: 18; font.bold: true
                            }
                        }
                    }
                    Rectangle {
                        width: 200; height: 60; radius: 8
                        color: (colors.graphBg || "#0f172a"); border.color: colors.border || "#334155"
                        Column {
                            anchors.centerIn: parent; spacing: 2
                            Text { text: "Pendiente de picos"; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 10 }
                            Text {
                                text: enhancedCyclesDialog.eData
                                    ? enhancedCyclesDialog.eTrendSlope.toFixed(6) + "/ciclo"
                                    : "-"
                                color: colors.text || "#e2e8f0"; font.pixelSize: 16; font.bold: true
                            }
                        }
                    }
                    Rectangle {
                        width: 140; height: 60; radius: 8
                        color: (colors.graphBg || "#0f172a"); border.color: colors.border || "#334155"
                        Column {
                            anchors.centerIn: parent; spacing: 2
                            Text { text: "Total ciclos"; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 10 }
                            Text {
                                text: enhancedCyclesDialog.eData && enhancedCyclesDialog.eCycles
                                    ? enhancedCyclesDialog.eCycles.length.toString() : "0"
                                color: colors.accent || "#06b6d4"; font.pixelSize: 22; font.bold: true
                            }
                        }
                    }
                }

                // Peak evolution chart
                Text { text: "Evolución pico por ciclo"; color: colors.accent || "#06b6d4"; font.pixelSize: 14; font.bold: true }
                Canvas {
                    Layout.fillWidth: true; height: 140
                    onPaint: {
                        var ctx3 = getContext("2d")
                        ctx3.clearRect(0, 0, width, height)
                        if (!enhancedCyclesDialog.eData || !enhancedCyclesDialog.eCycles) return
                        var cyc = enhancedCyclesDialog.eCycles
                        if (cyc.length < 2) return
                        var pad3 = {l: 50, r: 10, t: 10, b: 20}
                        var w3 = width - pad3.l - pad3.r, h3 = height - pad3.t - pad3.b
                        var ymn = cyc[0].vmax, ymx = cyc[0].vmax
                        for (var k = 1; k < cyc.length; k++) {
                            if (cyc[k].vmax < ymn) ymn = cyc[k].vmax
                            if (cyc[k].vmax > ymx) ymx = cyc[k].vmax
                        }
                        var yr = ymx - ymn || 1
                        ymn -= yr * 0.1; ymx += yr * 0.1; yr = ymx - ymn
                        // Grid
                        ctx3.strokeStyle = (colors.border || "#334155") + "40"; ctx3.lineWidth = 0.5
                        for (var g = 0; g < 5; g++) {
                            var gy = pad3.t + (g / 4) * h3
                            ctx3.beginPath(); ctx3.moveTo(pad3.l, gy); ctx3.lineTo(pad3.l + w3, gy); ctx3.stroke()
                            ctx3.fillStyle = colors.textSecondary || "#94a3b8"; ctx3.font = "9px Consolas"
                            ctx3.fillText((ymx - (g / 4) * yr).toFixed(2), 2, gy + 3)
                        }
                        // Peak line
                        ctx3.strokeStyle = "#06b6d4"; ctx3.lineWidth = 2
                        ctx3.beginPath()
                        for (k = 0; k < cyc.length; k++) {
                            var px = pad3.l + (k / (cyc.length - 1)) * w3
                            var py = pad3.t + h3 - ((cyc[k].vmax - ymn) / yr) * h3
                            if (k === 0) ctx3.moveTo(px, py); else ctx3.lineTo(px, py)
                        }
                        ctx3.stroke()
                        // Dots
                        ctx3.fillStyle = "#06b6d4"
                        for (k = 0; k < cyc.length; k++) {
                            px = pad3.l + (k / (cyc.length - 1)) * w3
                            py = pad3.t + h3 - ((cyc[k].vmax - ymn) / yr) * h3
                            ctx3.beginPath(); ctx3.arc(px, py, 3, 0, 6.28); ctx3.fill()
                        }
                        // Trend line
                        if (enhancedCyclesDialog.eTrendSlope !== 0) {
                            ctx3.strokeStyle = "#ef4444"; ctx3.lineWidth = 1.5; ctx3.setLineDash([5, 3])
                            var tSlope = enhancedCyclesDialog.eTrendSlope
                            var y0 = cyc[0].vmax
                            var ty1 = pad3.t + h3 - ((y0 - ymn) / yr) * h3
                            var tyN = pad3.t + h3 - ((y0 + tSlope * (cyc.length - 1) - ymn) / yr) * h3
                            ctx3.beginPath(); ctx3.moveTo(pad3.l, ty1); ctx3.lineTo(pad3.l + w3, tyN); ctx3.stroke()
                            ctx3.setLineDash([])
                        }
                    }
                    Component.onCompleted: requestPaint()
                }

                // Cycle detail table
                Text { text: "Detalle por ciclo"; color: colors.accent || "#06b6d4"; font.pixelSize: 14; font.bold: true }
                Row {
                    spacing: 1
                    Repeater {
                        model: ["#", "Duración", "Mín", "Máx", "Delta", "Media", "Energía"]
                        Rectangle {
                            required property string modelData
                            width: modelData === "#" ? 35 : 90; height: 24
                            color: colors.surface || "#282840"
                            Text { anchors.centerIn: parent; text: modelData; color: colors.accent || "#06b6d4"; font.pixelSize: 11; font.bold: true }
                        }
                    }
                }
                Repeater {
                    model: enhancedCyclesDialog.eData ? Math.min(enhancedCyclesDialog.eCycles.length, 30) : 0
                    Row {
                        required property int index
                        property var cc: enhancedCyclesDialog.eCycles[index]
                        spacing: 1
                        Rectangle { width: 35; height: 22; color: index % 2 === 0 ? "#1e293b" : "transparent"
                            Text { anchors.centerIn: parent; text: cc.idx; color: colors.text || "#e2e8f0"; font.pixelSize: 10; font.bold: true } }
                        Rectangle { width: 90; height: 22; color: index % 2 === 0 ? "#1e293b" : "transparent"
                            Text { anchors.centerIn: parent; text: cc.duration < 60 ? cc.duration.toFixed(1) + "s" : (cc.duration / 60).toFixed(2) + "min"; color: colors.text || "#e2e8f0"; font.pixelSize: 10 } }
                        Rectangle { width: 90; height: 22; color: index % 2 === 0 ? "#1e293b" : "transparent"
                            Text { anchors.centerIn: parent; text: cc.vmin.toFixed(4); color: "#3b82f6"; font.pixelSize: 10 } }
                        Rectangle { width: 90; height: 22; color: index % 2 === 0 ? "#1e293b" : "transparent"
                            Text { anchors.centerIn: parent; text: cc.vmax.toFixed(4); color: "#ef4444"; font.pixelSize: 10 } }
                        Rectangle { width: 90; height: 22; color: index % 2 === 0 ? "#1e293b" : "transparent"
                            Text { anchors.centerIn: parent; text: cc.delta.toFixed(4); color: "#f59e0b"; font.pixelSize: 10 } }
                        Rectangle { width: 90; height: 22; color: index % 2 === 0 ? "#1e293b" : "transparent"
                            Text { anchors.centerIn: parent; text: cc.mean !== undefined ? cc.mean.toFixed(4) : "-"; color: colors.text || "#e2e8f0"; font.pixelSize: 10 } }
                        Rectangle { width: 90; height: 22; color: index % 2 === 0 ? "#1e293b" : "transparent"
                            Text { anchors.centerIn: parent; text: cc.energy_proxy !== undefined ? cc.energy_proxy.toFixed(1) : "-"; color: "#10b981"; font.pixelSize: 10 } }
                    }
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  EXPORT ALL DECODED CSV DIALOG
    // ═══════════════════════════════════════════
    FileDialog {
        id: saveAllCsvDialog
        title: "Exportar todos los datos decodificados"
        fileMode: FileDialog.SaveFile
        nameFilters: ["CSV files (*.csv)"]
        currentFolder: graphManager ? ("file:///" + graphManager.logsDirectory()) : ""
        onAccepted: {
            var path = selectedFile.toString()
            if (Qt.platform.os === "windows") path = path.replace("file:///", "")
            else path = path.replace("file://", "")
            path = decodeURIComponent(path)
            if (!path.toLowerCase().endsWith(".csv")) path += ".csv"
            if (graphWidgetProvider && contextMenuGraphId) {
                var err = graphWidgetProvider.exportAllDecodedCsv(contextMenuGraphId, path)
                if (err === "") {
                    toastText.text = tr("saved_ok")
                    toastPopup.open()
                } else {
                    toastText.text = "Error: " + err
                    toastPopup.open()
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  BMS CSV EXPORT DIALOGS (Save single table / Save folder)
    //  Format: compañero (sep=';', decimal=',', nombres de archivo mapeados)
    // ═══════════════════════════════════════════
    FileDialog {
        id: bmsSaveTableCsvDialog
        title: "Exportar tabla BMS a CSV"
        fileMode: FileDialog.SaveFile
        nameFilters: ["CSV files (*.csv)"]
        defaultSuffix: "csv"

        // contexto
        property string pendingTable: ""
        property var statusCallback: null   // function(msg) { ... } opcional
        property string toastFallback: ""    // mensaje toast si no hay callback

        function _toLocalPath(urlStr) {
            var p = String(urlStr)
            if (Qt.platform.os === "windows") p = p.replace("file:///", "")
            else p = p.replace("file://", "")
            return decodeURIComponent(p)
        }

        onAccepted: {
            var path = _toLocalPath(selectedFile)
            if (!path.toLowerCase().endsWith(".csv")) path += ".csv"
            var r = bmsManager.exportTableCsv(pendingTable, path)
            var msg = r.error ? ("✗ " + r.error) : ("✓ " + r.rows + " filas → " + path)
            if (statusCallback) statusCallback(msg)
            else { toastText.text = msg; toastPopup.open() }
        }
    }

    FolderDialog {
        id: bmsExportTablesFolderDialog
        title: "Seleccionar carpeta destino (se creará CSV_tables/)"

        property var pendingTables: []
        property var statusCallback: null
        property string familyLabel: ""

        function _toLocalPath(urlStr) {
            var p = String(urlStr)
            if (Qt.platform.os === "windows") p = p.replace("file:///", "")
            else p = p.replace("file://", "")
            return decodeURIComponent(p)
        }

        onAccepted: {
            var folder = _toLocalPath(selectedFolder)
            var msg
            if (pendingTables.length === 0) {
                var r1 = bmsManager.exportAllTables(folder)
                if (r1.error) msg = "✗ " + r1.error
                else {
                    var total = 0
                    for (var k in r1.results) total += r1.results[k]
                    msg = "✓ " + Object.keys(r1.results).length + " CSVs (" + total + " filas) → " + r1.folder
                }
            } else {
                var r2 = bmsManager.exportTablesToFolder(pendingTables, folder)
                if (r2.error && r2.ok === 0) msg = "✗ " + r2.error
                else {
                    var prefix = familyLabel ? ("✓ " + familyLabel + " → ") : "✓ "
                    msg = prefix + r2.ok + " tablas, " + r2.rows + " filas → " + r2.folder
                    if (r2.error) msg += " (avisos: " + r2.error + ")"
                }
            }
            if (statusCallback) statusCallback(msg)
            else { toastText.text = msg; toastPopup.open() }
        }
    }

    Dialog {
        id: statsDialog
        title: tr("stats_title")
        anchors.centerIn: parent
        width: 420
        height: Math.min(statsDialogBodyCol.implicitHeight + 160, root.height * 0.8)
        modal: true
        padding: 20
        topPadding: 0

        background: Rectangle {
            color: colors.surface || "#282840"
            radius: 16
            border.color: colors.border || "#334155"
            border.width: 1
        }

        header: Rectangle {
            color: "transparent"
            implicitHeight: 52
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20; anchors.rightMargin: 20
                spacing: 10
                Image {
                    source: iconSource("fa5s.chart-bar", colors.accent || "#06b6d4", 20)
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

        footer: DialogButtonBox {
            background: Rectangle { color: "transparent" }
            alignment: Qt.AlignRight
            padding: 12

            Button {
                text: "OK"
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
                contentItem: Text { text: parent.text; color: "#ffffff"; font.pixelSize: 13; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                background: Rectangle { radius: 8; color: parent.down ? Qt.darker(colors.accent || "#06b6d4", 1.2) : (parent.hovered ? Qt.lighter(colors.accent || "#06b6d4", 1.15) : (colors.accent || "#06b6d4")) }
                implicitWidth: 80; implicitHeight: 36
            }
        }

        contentItem: Rectangle {
            radius: 10
            color: colors.background || "#1e1e2e"
            clip: true

            Flickable {
                id: statsFlickable
                anchors.fill: parent
                anchors.margins: 12
                contentWidth: width
                contentHeight: statsDialogBodyCol.implicitHeight
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: statsDialogBodyCol
                    width: statsFlickable.width
                    spacing: 8

                    Rectangle {
                        width: parent.width
                        height: statsLegendItems.implicitHeight + 14
                        radius: 6
                        color: (colors.accent || "#06b6d4") + "10"
                        border.color: (colors.accent || "#06b6d4") + "30"
                        border.width: 1
                        Column {
                            id: statsLegendItems
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 7 }
                            spacing: 2
                            Text { text: "\ud83d\udcca Leyenda:"; color: colors.accent || "#06b6d4"; font.pixelSize: 12; font.family: "Consolas"; font.bold: true }
                            Text { text: "  Puntos \u2014 Total de muestras registradas"; color: "#94a3b8"; font.pixelSize: 11; font.family: "Consolas" }
                            Text { text: "  Min \u2014 Valor m\u00ednimo registrado"; color: "#4ade80"; font.pixelSize: 11; font.family: "Consolas" }
                            Text { text: "  Max \u2014 Valor m\u00e1ximo registrado"; color: "#f87171"; font.pixelSize: 11; font.family: "Consolas" }
                            Text { text: "  Media \u2014 Promedio aritm\u00e9tico"; color: colors.text || "#e2e8f0"; font.pixelSize: 11; font.family: "Consolas" }
                            Text { text: "  Std (\u03c3) \u2014 Desviaci\u00f3n est\u00e1ndar (dispersi\u00f3n)"; color: "#fbbf24"; font.pixelSize: 11; font.family: "Consolas" }
                            Text { text: "  Rango X \u2014 Intervalo del eje temporal"; color: "#94a3b8"; font.pixelSize: 11; font.family: "Consolas" }
                            Text { text: "  Ciclos \u2014 Oscilaciones completas detectadas"; color: "#94a3b8"; font.pixelSize: 11; font.family: "Consolas" }
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: (colors.border || "#334155") + "60" }

                    Text {
                        id: statsDialogBody
                        width: parent.width
                        color: colors.text || "#e2e8f0"
                        font.pixelSize: 14
                        font.family: "Consolas"
                        wrapMode: Text.WordWrap
                    }
                }

                ScrollBar.vertical: ScrollBar {
                    policy: statsFlickable.contentHeight > statsFlickable.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                    contentItem: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: colors.accent || "#06b6d4"
                        opacity: 0.6
                    }
                    background: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: colors.border || "#334155"
                        opacity: 0.3
                    }
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  ALL STATS SUMMARY DIALOG
    // ═══════════════════════════════════════════
    Dialog {
        id: allStatsDialog
        title: "Resumen de parámetros"
        anchors.centerIn: parent
        width: Math.min(720, root.width * 0.85)
        height: Math.min(allStatsColumn.implicitHeight + 160, root.height * 0.85)
        modal: true
        padding: 0
        topPadding: 0

        property var statsData: []

        function loadStats(graphId) {
            if (!graphWidgetProvider) return
            var raw = graphWidgetProvider.getAllDecodedStats(graphId)
            try { statsData = JSON.parse(raw) } catch(e) { statsData = [] }
        }

        background: Rectangle {
            color: colors.surface || "#282840"
            radius: 16
            border.color: colors.border || "#334155"
            border.width: 1
        }

        header: Rectangle {
            color: "transparent"
            implicitHeight: 52
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20; anchors.rightMargin: 20
                spacing: 10
                Image {
                    source: iconSource("fa5s.table", colors.accent || "#06b6d4", 20)
                    sourceSize: Qt.size(20, 20); smooth: true
                }
                Text {
                    text: "Estadísticas — Todos los parámetros (" + allStatsDialog.statsData.length + ")"
                    color: colors.text || "#e2e8f0"
                    font.pixelSize: 16; font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }

        footer: DialogButtonBox {
            background: Rectangle { color: "transparent" }
            alignment: Qt.AlignRight
            padding: 12
            Button {
                text: "OK"
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
                contentItem: Text { text: parent.text; color: "#ffffff"; font.pixelSize: 13; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                background: Rectangle { radius: 8; color: parent.down ? Qt.darker(colors.accent || "#06b6d4", 1.2) : (parent.hovered ? Qt.lighter(colors.accent || "#06b6d4", 1.15) : (colors.accent || "#06b6d4")) }
                implicitWidth: 80; implicitHeight: 36
            }
        }

        contentItem: Rectangle {
            radius: 10
            color: colors.background || "#1e1e2e"
            clip: true

            Flickable {
                id: allStatsFlick
                anchors.fill: parent
                anchors.margins: 8
                contentWidth: width
                contentHeight: allStatsColumn.implicitHeight
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: allStatsColumn
                    width: allStatsFlick.width
                    spacing: 0

                    // Legend
                    Rectangle {
                        width: parent.width
                        height: allStatsLegendItems.implicitHeight + 14
                        radius: 6
                        color: (colors.accent || "#06b6d4") + "10"
                        border.color: (colors.accent || "#06b6d4") + "30"
                        border.width: 1
                        Column {
                            id: allStatsLegendItems
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 7 }
                            spacing: 2
                            Text { text: "\ud83d\udcca Descripci\u00f3n de columnas:"; color: colors.accent || "#06b6d4"; font.pixelSize: 11; font.family: "Consolas"; font.bold: true }
                            Text { text: "  Par\u00e1metro \u2014 Nombre del canal decodificado"; color: "#94a3b8"; font.pixelSize: 10; font.family: "Consolas" }
                            Text { text: "  Uds \u2014 Unidades de medida del par\u00e1metro"; color: "#94a3b8"; font.pixelSize: 10; font.family: "Consolas" }
                            Text { text: "  Min \u2014 Valor m\u00ednimo registrado"; color: "#4ade80"; font.pixelSize: 10; font.family: "Consolas" }
                            Text { text: "  Max \u2014 Valor m\u00e1ximo registrado"; color: "#f87171"; font.pixelSize: 10; font.family: "Consolas" }
                            Text { text: "  Media \u2014 Promedio aritm\u00e9tico de los valores"; color: colors.text || "#e2e8f0"; font.pixelSize: 10; font.family: "Consolas" }
                            Text { text: "  \u03c3 \u2014 Desviaci\u00f3n est\u00e1ndar (dispersi\u00f3n respecto a la media)"; color: "#fbbf24"; font.pixelSize: 10; font.family: "Consolas" }
                            Text { text: "  N \u2014 N\u00famero total de muestras v\u00e1lidas"; color: "#94a3b8"; font.pixelSize: 10; font.family: "Consolas" }
                        }
                    }
                    Item { width: 1; height: 6 }

                    // Table header
                    Row {
                        width: parent.width
                        spacing: 0
                        Rectangle {
                            width: parent.width * 0.32; height: 28
                            color: (colors.accent || "#06b6d4") + "20"
                            Text { anchors.centerIn: parent; text: "Parámetro"; color: colors.accent || "#06b6d4"; font.pixelSize: 11; font.bold: true; font.family: "Consolas" }
                        }
                        Rectangle {
                            width: parent.width * 0.10; height: 28
                            color: (colors.accent || "#06b6d4") + "20"
                            Text { anchors.centerIn: parent; text: "Uds"; color: colors.accent || "#06b6d4"; font.pixelSize: 11; font.bold: true; font.family: "Consolas" }
                        }
                        Rectangle {
                            width: parent.width * 0.12; height: 28
                            color: (colors.accent || "#06b6d4") + "20"
                            Text { anchors.centerIn: parent; text: "Min"; color: colors.accent || "#06b6d4"; font.pixelSize: 11; font.bold: true; font.family: "Consolas" }
                        }
                        Rectangle {
                            width: parent.width * 0.12; height: 28
                            color: (colors.accent || "#06b6d4") + "20"
                            Text { anchors.centerIn: parent; text: "Max"; color: colors.accent || "#06b6d4"; font.pixelSize: 11; font.bold: true; font.family: "Consolas" }
                        }
                        Rectangle {
                            width: parent.width * 0.12; height: 28
                            color: (colors.accent || "#06b6d4") + "20"
                            Text { anchors.centerIn: parent; text: "Media"; color: colors.accent || "#06b6d4"; font.pixelSize: 11; font.bold: true; font.family: "Consolas" }
                        }
                        Rectangle {
                            width: parent.width * 0.12; height: 28
                            color: (colors.accent || "#06b6d4") + "20"
                            Text { anchors.centerIn: parent; text: "σ"; color: colors.accent || "#06b6d4"; font.pixelSize: 11; font.bold: true; font.family: "Consolas" }
                        }
                        Rectangle {
                            width: parent.width * 0.10; height: 28
                            color: (colors.accent || "#06b6d4") + "20"
                            Text { anchors.centerIn: parent; text: "N"; color: colors.accent || "#06b6d4"; font.pixelSize: 11; font.bold: true; font.family: "Consolas" }
                        }
                    }

                    // Table rows
                    Repeater {
                        model: allStatsDialog.statsData
                        Row {
                            required property var modelData
                            required property int index
                            width: allStatsColumn.width
                            spacing: 0
                            property color rowBg: index % 2 === 0 ? "transparent" : (colors.surface || "#282840") + "40"
                            Rectangle {
                                width: parent.width * 0.32; height: 24; color: rowBg
                                Text {
                                    anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.name || ""; color: colors.text || "#e2e8f0"; font.pixelSize: 10; font.family: "Consolas"
                                    elide: Text.ElideRight; width: parent.width - 8
                                }
                            }
                            Rectangle {
                                width: parent.width * 0.10; height: 24; color: rowBg
                                Text { anchors.centerIn: parent; text: modelData.unit || ""; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 10; font.family: "Consolas" }
                            }
                            Rectangle {
                                width: parent.width * 0.12; height: 24; color: rowBg
                                Text { anchors.centerIn: parent; text: modelData.min !== undefined ? modelData.min.toFixed(2) : ""; color: "#4ade80"; font.pixelSize: 10; font.family: "Consolas" }
                            }
                            Rectangle {
                                width: parent.width * 0.12; height: 24; color: rowBg
                                Text { anchors.centerIn: parent; text: modelData.max !== undefined ? modelData.max.toFixed(2) : ""; color: "#f87171"; font.pixelSize: 10; font.family: "Consolas" }
                            }
                            Rectangle {
                                width: parent.width * 0.12; height: 24; color: rowBg
                                Text { anchors.centerIn: parent; text: modelData.mean !== undefined ? modelData.mean.toFixed(2) : ""; color: colors.text || "#e2e8f0"; font.pixelSize: 10; font.family: "Consolas" }
                            }
                            Rectangle {
                                width: parent.width * 0.12; height: 24; color: rowBg
                                Text { anchors.centerIn: parent; text: modelData.std !== undefined ? modelData.std.toFixed(4) : ""; color: "#fbbf24"; font.pixelSize: 10; font.family: "Consolas" }
                            }
                            Rectangle {
                                width: parent.width * 0.10; height: 24; color: rowBg
                                Text { anchors.centerIn: parent; text: modelData.count !== undefined ? modelData.count : ""; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 10; font.family: "Consolas" }
                            }
                        }
                    }
                }

                ScrollBar.vertical: ScrollBar {
                    policy: allStatsFlick.contentHeight > allStatsFlick.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                    contentItem: Rectangle { implicitWidth: 6; radius: 3; color: colors.accent || "#06b6d4"; opacity: 0.6 }
                    background: Rectangle { implicitWidth: 6; radius: 3; color: colors.border || "#334155"; opacity: 0.3 }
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
        height: 220
        modal: true
        padding: 20
        topPadding: 0

        background: Rectangle {
            color: colors.surface || "#282840"
            radius: 16
            border.color: colors.border || "#334155"
            border.width: 1
        }

        header: Rectangle {
            color: "transparent"
            implicitHeight: 52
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

        footer: DialogButtonBox {
            background: Rectangle { color: "transparent" }
            alignment: Qt.AlignRight
            padding: 12

            Button {
                text: "OK"
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
                contentItem: Text { text: parent.text; color: "#ffffff"; font.pixelSize: 13; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                background: Rectangle { radius: 8; color: parent.down ? Qt.darker(colors.accent || "#06b6d4", 1.2) : (parent.hovered ? Qt.lighter(colors.accent || "#06b6d4", 1.15) : (colors.accent || "#06b6d4")) }
                implicitWidth: 80; implicitHeight: 36
            }
            Button {
                text: tr("cancel") || "Cancel"
                DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
                contentItem: Text { text: parent.text; color: colors.textSecondary || "#94a3b8"; font.pixelSize: 13; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                background: Rectangle { radius: 8; color: parent.down ? (colors.hover || "#334155") : (parent.hovered ? (colors.hover || "#334155") : "transparent"); border.color: colors.border || "#334155"; border.width: 1 }
                implicitWidth: 80; implicitHeight: 36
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
                renameVersion++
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

    // ═══════════════════════════════════════════
    //  COM15 STANDALONE ANALYSIS POPUP
    // ═══════════════════════════════════════════
    Popup {
        id: com15StandalonePopup
        parent: Overlay.overlay
        modal: true
        dim: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        width: root.width
        height: root.height
        x: 0; y: 0
        padding: 0

        property string selectedFolder: ""
        property string lastFolder: ""
        property var lastFolderInfo: ({})
        // Loading overlay state (driven by bmsManager.loadingProgress)
        property bool loadingActive: false
        property string loadingMessage: ""
        property real loadingPercent: 0
        property string _pendingFolder: ""

        background: Rectangle {
            color: colors.background || "#1e1e2e"
        }

        function refreshLastFolder() {
            if (!bmsManager) {
                com15StandalonePopup.lastFolder = ""
                com15StandalonePopup.lastFolderInfo = {}
                return
            }
            var folder = bmsManager.lastFolder()
            com15StandalonePopup.lastFolder = folder
            if (folder !== "")
                com15StandalonePopup.lastFolderInfo = bmsManager.inspectFolderDb(folder)
            else
                com15StandalonePopup.lastFolderInfo = {}
        }

        function enterFolder(folder) {
            if (!folder) return
            // Step 1: show overlay immediately and yield so it paints first
            com15StandalonePopup._pendingFolder = folder
            com15StandalonePopup.loadingActive = true
            com15StandalonePopup.loadingMessage = "Preparando análisis…"
            com15StandalonePopup.loadingPercent = 0
            Qt.callLater(com15StandalonePopup._runEnterFolderHeavy)
        }

        function _runEnterFolderHeavy() {
            // Heavy work: persists folder, activates the panel Loader which
            // triggers openDatabase + dashboard refresh. Python emits
            // loadingProgress signals during the slow backfill.
            var folder = com15StandalonePopup._pendingFolder
            if (!folder) {
                com15StandalonePopup.loadingActive = false
                return
            }
            com15StandalonePopup.loadingMessage = "Guardando preferencia…"
            com15StandalonePopup.loadingPercent = 1
            if (bmsManager) bmsManager.setLastFolder(folder)
            com15StandalonePopup.selectedFolder = folder
            // Activating the loader runs the panel construction synchronously;
            // openDatabase inside it will pump processEvents() so the overlay
            // updates while the backfill progresses.
            com15StandalonePanelLoader.active = true
            // Loader.onLoaded will fire bmsContainer.onVisibleChanged which
            // calls openDatabase. The loadingFinished signal hides this overlay.
        }

        // ── Connect to manager's progress signals ──
        Connections {
            target: bmsManager
            ignoreUnknownSignals: true
            function onLoadingProgress(message, percent) {
                if (com15StandalonePopup.loadingActive) {
                    com15StandalonePopup.loadingMessage = message
                    if (percent >= 0)
                        com15StandalonePopup.loadingPercent = percent
                }
            }
            function onLoadingFinished() {
                if (com15StandalonePopup.loadingActive) {
                    com15StandalonePopup.loadingPercent = 100
                    com15StandalonePopup.loadingMessage = "Listo"
                    // Brief delay so the user sees the "Listo" state before fade
                    hideOverlayTimer.restart()
                }
            }
        }

        Timer {
            id: hideOverlayTimer
            interval: 350
            repeat: false
            onTriggered: com15StandalonePopup.loadingActive = false
        }

        onAboutToShow: {
            // Reset transient state each time it opens, but recover last folder
            com15StandalonePopup.selectedFolder = ""
            com15StandalonePanelLoader.active = false
            com15StandalonePopup.loadingActive = false
            com15StandalonePopup.loadingPercent = 0
            com15StandalonePopup.loadingMessage = ""
            refreshLastFolder()
        }

        FolderDialog {
            id: com15FolderDialog
            title: "Seleccionar carpeta con logs BMS COM15"
            currentFolder: {
                if (com15StandalonePopup.lastFolder !== "")
                    return "file:///" + com15StandalonePopup.lastFolder
                return graphManager ? ("file:///" + graphManager.logsDirectory()) : ""
            }
            onAccepted: {
                var p = selectedFolder.toString()
                if (Qt.platform.os === "windows") p = p.replace("file:///", "")
                else p = p.replace("file://", "")
                p = decodeURIComponent(p)
                com15StandalonePopup.enterFolder(p)
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Top bar
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 56
                color: colors.surface || "#282840"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 16
                    spacing: 12

                    Image {
                        source: iconSource("fa5s.microchip", colors.accent || "#06b6d4", 22)
                        sourceSize: Qt.size(22, 22); smooth: true
                    }
                    Text {
                        text: "Com15 análisis"
                        color: colors.text || "#e2e8f0"
                        font.pixelSize: 18; font.bold: true
                    }
                    Text {
                        visible: com15StandalonePopup.selectedFolder !== ""
                        text: "— " + com15StandalonePopup.selectedFolder
                        color: colors.textSecondary || "#94a3b8"
                        font.pixelSize: 12
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }
                    Item {
                        Layout.fillWidth: true
                        visible: com15StandalonePopup.selectedFolder === ""
                    }

                    // Change folder
                    Rectangle {
                        Layout.preferredWidth: 200
                        Layout.preferredHeight: 36
                        radius: 8
                        color: com15FolderMA.containsMouse
                            ? (colors.hover || "#334155") : (colors.background || "#1e1e2e")
                        border.color: colors.border || "#334155"
                        border.width: 1

                        Row {
                            anchors.centerIn: parent; spacing: 8
                            Image {
                                source: iconSource("fa5s.folder-open", colors.text || "#e2e8f0", 13)
                                sourceSize: Qt.size(13, 13); smooth: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: com15StandalonePopup.selectedFolder === ""
                                    ? "Seleccionar carpeta…" : "Cambiar carpeta"
                                color: colors.text || "#e2e8f0"
                                font.pixelSize: 13
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            id: com15FolderMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: com15FolderDialog.open()
                        }
                    }

                    // Close
                    Rectangle {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        radius: 8
                        color: com15CloseMA.containsMouse ? (colors.danger || "#ef4444") : "transparent"
                        Image {
                            anchors.centerIn: parent
                            source: iconSource("fa5s.times",
                                com15CloseMA.containsMouse ? "#ffffff" : (colors.text || "#e2e8f0"), 16)
                            sourceSize: Qt.size(16, 16); smooth: true
                        }
                        MouseArea {
                            id: com15CloseMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: com15StandalonePopup.close()
                        }
                    }
                }
            }

            // Body: either prompt or embedded BMS panel
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // ── Entry view: shown until a folder is loaded ──
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 18
                    width: Math.min(640, parent.width - 80)
                    visible: com15StandalonePopup.selectedFolder === ""

                    // Header
                    Image {
                        Layout.alignment: Qt.AlignHCenter
                        source: iconSource("fa5s.folder-open", colors.accent || "#06b6d4", 56)
                        sourceSize: Qt.size(56, 56); smooth: true
                        opacity: 0.85
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: com15StandalonePopup.lastFolder !== ""
                              ? "Última carpeta analizada"
                              : "Selecciona una carpeta con logs COM15"
                        color: colors.text || "#e2e8f0"
                        font.pixelSize: 18; font.bold: true
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: com15StandalonePopup.lastFolder !== ""
                              ? "Puedes continuar con esta carpeta o seleccionar otra distinta."
                              : "Abrirá bms_data.db o importará logs sin necesidad de cargar una gráfica."
                        color: colors.textSecondary || "#94a3b8"
                        font.pixelSize: 13
                    }

                    // ── Last-folder card ──
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: lastFolderCol.implicitHeight + 24
                        visible: com15StandalonePopup.lastFolder !== ""
                        radius: 10
                        color: (colors.surface || "#282840")
                        border.color: (colors.border || "#334155")
                        border.width: 1

                        ColumnLayout {
                            id: lastFolderCol
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 8

                            // Path row
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Image {
                                    source: iconSource("fa5s.folder", colors.accent || "#06b6d4", 14)
                                    sourceSize: Qt.size(14, 14); smooth: true
                                }
                                Text {
                                    text: com15StandalonePopup.lastFolder
                                    color: colors.text || "#e2e8f0"
                                    font.pixelSize: 13
                                    font.family: "Consolas"
                                    elide: Text.ElideMiddle
                                    Layout.fillWidth: true
                                }
                            }

                            // Status badges
                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                // DB badge
                                Rectangle {
                                    visible: true
                                    width: dbBadgeText.implicitWidth + 18
                                    height: 22; radius: 11
                                    property bool dbOk: !!com15StandalonePopup.lastFolderInfo
                                                        && com15StandalonePopup.lastFolderInfo.db_exists === true
                                    color: dbOk ? "#10b98122" : "#f59e0b22"
                                    border.color: dbOk ? "#10b981" : "#f59e0b"
                                    border.width: 1
                                    Text {
                                        id: dbBadgeText
                                        anchors.centerIn: parent
                                        text: parent.dbOk
                                              ? "✓ bms_data.db"
                                              : "⚠ sin bms_data.db"
                                        color: parent.dbOk ? "#10b981" : "#f59e0b"
                                        font.pixelSize: 11; font.bold: true
                                    }
                                }

                                // Reports badge
                                Rectangle {
                                    visible: !!com15StandalonePopup.lastFolderInfo
                                             && com15StandalonePopup.lastFolderInfo.db_exists === true
                                    width: rBadgeText.implicitWidth + 18
                                    height: 22; radius: 11
                                    color: (colors.accent || "#06b6d4") + "22"
                                    border.color: colors.accent || "#06b6d4"
                                    border.width: 1
                                    Text {
                                        id: rBadgeText
                                        anchors.centerIn: parent
                                        text: {
                                            var info = com15StandalonePopup.lastFolderInfo || {}
                                            var n = info.reports_count || 0
                                            var c14 = info.com14_count || 0
                                            var c15 = info.com15_count || 0
                                            return n + " reports (" + c15 + " COM15 · " + c14 + " COM14)"
                                        }
                                        color: colors.accent || "#06b6d4"
                                        font.pixelSize: 11; font.bold: true
                                    }
                                }

                                // Pending logs badge
                                Rectangle {
                                    visible: !!com15StandalonePopup.lastFolderInfo
                                             && (com15StandalonePopup.lastFolderInfo.candidates_unprocessed || 0) > 0
                                    width: pendBadgeText.implicitWidth + 18
                                    height: 22; radius: 11
                                    color: "#f59e0b22"
                                    border.color: "#f59e0b"
                                    border.width: 1
                                    Text {
                                        id: pendBadgeText
                                        anchors.centerIn: parent
                                        text: (com15StandalonePopup.lastFolderInfo.candidates_unprocessed || 0)
                                              + " logs sin importar"
                                        color: "#f59e0b"
                                        font.pixelSize: 11; font.bold: true
                                    }
                                }
                            }

                            // Last processed timestamp
                            Text {
                                visible: !!com15StandalonePopup.lastFolderInfo
                                         && (com15StandalonePopup.lastFolderInfo.last_processed || "") !== ""
                                text: "Última importación: "
                                      + (com15StandalonePopup.lastFolderInfo.last_processed || "")
                                color: (colors.textSecondary || "#94a3b8")
                                font.pixelSize: 11
                            }

                            // Action buttons
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Layout.topMargin: 4

                                // Continue
                                Rectangle {
                                    Layout.preferredWidth: 220
                                    Layout.preferredHeight: 40
                                    radius: 8
                                    color: continueMA.containsMouse
                                        ? (colors.accent || "#06b6d4")
                                        : (colors.primary || "#7c3aed")
                                    Row {
                                        anchors.centerIn: parent; spacing: 8
                                        Image {
                                            source: iconSource("fa5s.play", "#ffffff", 13)
                                            sourceSize: Qt.size(13, 13); smooth: true
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: "Continuar con esta carpeta"
                                            color: "#ffffff"
                                            font.pixelSize: 13; font.bold: true
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                    MouseArea {
                                        id: continueMA
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: com15StandalonePopup.enterFolder(com15StandalonePopup.lastFolder)
                                    }
                                }

                                // Change folder
                                Rectangle {
                                    Layout.preferredWidth: 180
                                    Layout.preferredHeight: 40
                                    radius: 8
                                    color: changeMA.containsMouse
                                        ? (colors.hover || "#334155")
                                        : "transparent"
                                    border.color: colors.border || "#334155"
                                    border.width: 1
                                    Row {
                                        anchors.centerIn: parent; spacing: 8
                                        Image {
                                            source: iconSource("fa5s.exchange-alt", colors.text || "#e2e8f0", 12)
                                            sourceSize: Qt.size(12, 12); smooth: true
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: "Cambiar carpeta"
                                            color: colors.text || "#e2e8f0"
                                            font.pixelSize: 13
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                    MouseArea {
                                        id: changeMA
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: com15FolderDialog.open()
                                    }
                                }
                            }
                        }
                    }

                    // ── First-time fallback button ──
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 240
                        Layout.preferredHeight: 44
                        visible: com15StandalonePopup.lastFolder === ""
                        radius: 10
                        color: com15PickMA.containsMouse
                            ? (colors.accent || "#06b6d4") : (colors.primary || "#7c3aed")
                        Text {
                            anchors.centerIn: parent
                            text: "Seleccionar carpeta"
                            color: "#ffffff"
                            font.pixelSize: 14; font.bold: true
                        }
                        MouseArea {
                            id: com15PickMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: com15FolderDialog.open()
                        }
                    }
                }

                // Embedded standalone panel
                Loader {
                    id: com15StandalonePanelLoader
                    anchors.fill: parent
                    active: false
                    sourceComponent: graphPanelComponent
                    onLoaded: {
                        if (item) {
                            item.bmsStandaloneFolder = com15StandalonePopup.selectedFolder
                            item.isBms = true
                            item.comSubtype = "com15"
                            item.bmsCurrentTab = 1
                        }
                    }
                }

                // ═══════════════════════════════════════════
                //  Loading overlay (shown while openDatabase
                //  + backfill run on the GUI thread)
                // ═══════════════════════════════════════════
                Rectangle {
                    id: loadingOverlay
                    anchors.fill: parent
                    visible: com15StandalonePopup.loadingActive
                color: Qt.rgba(0, 0, 0, 0.78)
                z: 999

                // Block clicks underneath
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {} // swallow
                    onWheel: function(w) { w.accepted = true }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(520, parent.width - 80)
                    height: loadingCol.implicitHeight + 40
                    radius: 14
                    color: colors.surface || "#282840"
                    border.color: colors.border || "#334155"
                    border.width: 1

                    ColumnLayout {
                        id: loadingCol
                        anchors.fill: parent
                        anchors.margins: 24
                        spacing: 16

                        // Spinner (rotating gear icon)
                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            width: 56; height: 56
                            Image {
                                id: spinnerImg
                                anchors.centerIn: parent
                                source: iconSource("fa5s.cog", colors.accent || "#06b6d4", 36)
                                sourceSize: Qt.size(36, 36)
                                smooth: true
                                RotationAnimation on rotation {
                                    running: com15StandalonePopup.loadingActive
                                    from: 0; to: 360
                                    duration: 1600
                                    loops: Animation.Infinite
                                }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "Cargando análisis COM15"
                            color: colors.text || "#e2e8f0"
                            font.pixelSize: 16; font.bold: true
                        }

                        // Status line (updated by Python progress signals)
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: com15StandalonePopup.loadingMessage
                            color: colors.textSecondary || "#94a3b8"
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }

                        // Progress bar
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 8
                            radius: 4
                            color: (colors.background || "#1e1e2e")
                            border.color: colors.border || "#334155"
                            border.width: 1
                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.margins: 1
                                width: Math.max(0, Math.min(1, com15StandalonePopup.loadingPercent / 100.0))
                                       * (parent.width - 2)
                                radius: 3
                                color: colors.accent || "#06b6d4"
                                Behavior on width { NumberAnimation { duration: 180 } }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: Math.round(com15StandalonePopup.loadingPercent) + " %"
                            color: colors.accent || "#06b6d4"
                            font.pixelSize: 11; font.bold: true
                        }

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: "La primera vez con bases grandes puede tardar unos segundos: se están reconstruyendo los rangos temporales de cada report."
                            color: (colors.textSecondary || "#94a3b8")
                            font.pixelSize: 10
                            opacity: 0.75
                        }
                    }
                }
                }   // close loadingOverlay
            }       // close body Item
        }           // close outer ColumnLayout
    }               // close Popup
}                   // close root Window
