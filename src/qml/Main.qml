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
    property int renameVersion: 0              // bump to force graph title refresh after rename
    property var selectedColumns: []          // selected column indices for multi-col CSV
    property var pendingColumns: []          // columns detected in multi-col CSV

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
            property string graphType: "line" // line|scatter|line_dots|bar|area|step|moving_avg|trend
            property bool is1553: false        // true for 1553 bus monitor analysis view
            property var analysisData: null    // cached 1553 analysis results
            property int hkIndex: -1           // current HK record navigator index
            property int hkCount: 0            // total HK records
            property var hkSnapshot: null       // current decoded HK snapshot info
            property var hkTimeSeries: null     // cached sparkline time-series data
            property var bitMapData: null       // cached bit-map layout for current HK record
            ListModel { id: hkFieldsModel }

            function loadHKSnapshot(idx) {
                var s = graphManager.getHKSnapshot(graphId, idx)
                hkSnapshot = s
                hkFieldsModel.clear()
                var ff = s.fields || []
                for (var i = 0; i < ff.length; i++) {
                    hkFieldsModel.append(ff[i])
                }
                // Load bit-map data
                bitMapData = graphManager.getBitMapData(graphId, idx)
                // Sync raw log viewer
                var ctx = graphManager.getRawLogContext(graphId, idx)
                bus1553Container.rawLogTotalLines = ctx.total_lines
                bus1553Container.rawLogTargetLine = ctx.record_line
            }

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
                    var meta = graphManager.getGraphMeta(graphId)
                    is1553 = (meta.format === "1553")
                    if (is1553) {
                        analysisData = graphManager.analyze1553(graphId)
                        // Initialize HK navigator
                        hkCount = analysisData.hk_count || 0
                        if (hkCount > 0) {
                            hkIndex = hkCount - 1
                            loadHKSnapshot(hkIndex)
                            hkTimeSeries = graphManager.getHKTimeSeries(graphId, 500)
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
                    visible: !panel.is1553

                    Image {
                        id: panelGraphImage
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        anchors.topMargin: 2
                        anchors.bottomMargin: 4
                        fillMode: Image.Stretch
                        cache: false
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

                            var result = graphWidgetProvider.getNearestPoint(
                                panel.graphId, plotNormX, plotNormY,
                                panel.zoomXMin, panel.zoomXMax,
                                panel.zoomYMin, panel.zoomYMax
                            )
                            if (result === "") { tooltipVisible = false; return }
                            var pt = JSON.parse(result)
                            // Position tooltip at the data point's screen location
                            var screenFracX = panelGraphImage.plotLeft + pt.px * (panelGraphImage.plotRight - panelGraphImage.plotLeft)
                            var screenFracY = panelGraphImage.plotTop + pt.py * (panelGraphImage.plotBottom - panelGraphImage.plotTop)
                            tooltipX = imgOffX + screenFracX * pw
                            tooltipY = imgOffY + screenFracY * ph
                            var xLabel = (panel.showUnits && panel.xUnit) ? panel.xUnit : "X"
                            var yLabel = (panel.showUnits && panel.yUnit) ? panel.yUnit : "Y"
                            dataXText = xLabel + ": " + pt.x
                            dataYText = yLabel + ": " + pt.y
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
                        function onThemeChanged() { panelGraphImage.reload() }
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

                    property int currentTab: 0   // 0=Telemetry, 1=Raw Log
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
                                    { label: tr("tab_raw_log"), icon: "fa5s.file-code" }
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
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle { Layout.fillWidth: true; height: 1; color: colors.border || "#334155" }

                        // ── TAB 0: Telemetry ──
                        Flickable {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: bus1553Container.currentTab === 0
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

                                Item { height: 8 }

                                // Summary cards
                                GridLayout {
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

                                // Message type breakdown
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

                                // ICD Decoded Telemetry Navigator
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: hkNavContent.implicitHeight + 16
                                    radius: 10
                                    color: (colors.surface || "#282840")
                                    border.color: (colors.accent || "#06b6d4") + "40"
                                    border.width: 1
                                    visible: panel.hkCount > 0
                                    Layout.topMargin: 8

                                    ColumnLayout {
                                        id: hkNavContent
                                        anchors.fill: parent; anchors.margins: 8
                                        spacing: 6

                                        // Title + record info
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Image {
                                                source: iconSource("fa5s.satellite-dish", colors.accent || "#06b6d4", 15)
                                                sourceSize: Qt.size(15, 15); smooth: true
                                            }
                                            Text {
                                                text: tr("decoded_telemetry")
                                                color: colors.text || "#e2e8f0"
                                                font.pixelSize: 14; font.bold: true
                                            }
                                            Item { Layout.fillWidth: true }
                                            // Record badge
                                            Rectangle {
                                                width: recBadgeText.implicitWidth + 14; height: 22; radius: 6
                                                color: (colors.accent || "#06b6d4") + "20"
                                                visible: panel.hkSnapshot !== null
                                                Text {
                                                    id: recBadgeText; anchors.centerIn: parent
                                                    text: panel.hkSnapshot ? ("#" + panel.hkSnapshot.record + "  " + panel.hkSnapshot.time_str) : ""
                                                    color: colors.accent || "#06b6d4"
                                                    font.pixelSize: 11; font.family: "Consolas"; font.bold: true
                                                }
                                            }
                                        }

                                        // Navigation bar: |< < slider > >|
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 4

                                            // First
                                            Rectangle {
                                                width: 28; height: 28; radius: 6
                                                color: hkFirstMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                                Image {
                                                    anchors.centerIn: parent
                                                    source: iconSource("fa5s.step-backward", panel.hkIndex > 0 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 12)
                                                    sourceSize: Qt.size(12, 12); smooth: true
                                                }
                                                MouseArea {
                                                    id: hkFirstMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: { if (panel.hkIndex > 0) { panel.hkIndex = 0; hkSlider.value = 0; panel.loadHKSnapshot(0) } }
                                                }
                                            }
                                            // Prev
                                            Rectangle {
                                                width: 28; height: 28; radius: 6
                                                color: hkPrevMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                                Image {
                                                    anchors.centerIn: parent
                                                    source: iconSource("fa5s.chevron-left", panel.hkIndex > 0 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 12)
                                                    sourceSize: Qt.size(12, 12); smooth: true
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

                                            // Slider
                                            Slider {
                                                id: hkSlider
                                                Layout.fillWidth: true
                                                from: 0; to: Math.max(panel.hkCount - 1, 0)
                                                stepSize: 1
                                                value: panel.hkIndex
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
                                                    width: 16; height: 16; radius: 8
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

                                            // Next
                                            Rectangle {
                                                width: 28; height: 28; radius: 6
                                                color: hkNextMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                                Image {
                                                    anchors.centerIn: parent
                                                    source: iconSource("fa5s.chevron-right", panel.hkIndex < panel.hkCount - 1 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 12)
                                                    sourceSize: Qt.size(12, 12); smooth: true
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
                                            // Last
                                            Rectangle {
                                                width: 28; height: 28; radius: 6
                                                color: hkLastMa.containsMouse ? (colors.hover || "#334155") : "transparent"
                                                Image {
                                                    anchors.centerIn: parent
                                                    source: iconSource("fa5s.step-forward", panel.hkIndex < panel.hkCount - 1 ? (colors.text || "#e2e8f0") : (colors.textSecondary || "#94a3b8"), 12)
                                                    sourceSize: Qt.size(12, 12); smooth: true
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

                                            // Position label
                                            Text {
                                                text: (panel.hkIndex + 1) + " / " + panel.hkCount
                                                color: colors.textSecondary || "#94a3b8"
                                                font.pixelSize: 11; font.family: "Consolas"
                                                Layout.preferredWidth: 80
                                                horizontalAlignment: Text.AlignRight
                                            }
                                        }


                                    }
                                }

                                // Decoded HK fields from current snapshot
                                Repeater {
                                    model: hkFieldsModel

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0

                                        Rectangle {
                                            id: fieldCard
                                            Layout.fillWidth: true
                                            height: 38; radius: 8
                                            color: model.changed ? (colors.danger || "#ef4444") + "18" : (colors.surface || "#282840")
                                            border.color: model.changed ? (colors.danger || "#ef4444") + "50" : "transparent"
                                            border.width: model.changed ? 1 : 0

                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                                spacing: 8

                                                // Change indicator dot
                                                Rectangle {
                                                    width: 6; height: 6; radius: 3
                                                    color: model.changed ? (colors.danger || "#ef4444") : "transparent"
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
                                                    color: model.type === "flag"
                                                           ? (model.value === "YES" ? (colors.danger || "#ef4444") : "#10b981")
                                                           : model.type === "enum"
                                                             ? (colors.accent || "#06b6d4")
                                                             : (colors.text || "#e2e8f0")
                                                    font.pixelSize: 13; font.bold: true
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
                                                    color: (colors.textSecondary || "#94a3b8") + "20"
                                                    Text {
                                                        id: rawHexLabel2; anchors.centerIn: parent
                                                        text: model.raw_hex
                                                        color: colors.textSecondary || "#94a3b8"
                                                        font.pixelSize: 10; font.family: "Consolas"
                                                    }
                                                }

                                                // Bit-map toggle button
                                                Rectangle {
                                                    id: bitMapToggleBtn
                                                    width: 28; height: 22; radius: 6
                                                    property bool expanded: false
                                                    color: expanded ? (colors.accent || "#06b6d4") + "30" : (colors.textSecondary || "#94a3b8") + "15"
                                                    border.color: expanded ? (colors.accent || "#06b6d4") + "60" : "transparent"
                                                    border.width: expanded ? 1 : 0

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: bitMapToggleBtn.expanded ? "▼" : "⊞"
                                                        color: bitMapToggleBtn.expanded ? (colors.accent || "#06b6d4") : (colors.textSecondary || "#94a3b8")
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

                                        // ── Collapsible Bit-Map Panel ──
                                        Rectangle {
                                            id: bitMapPanel
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: bitMapToggleBtn.expanded ? bitMapContent.implicitHeight + 16 : 0
                                            Layout.leftMargin: 4; Layout.rightMargin: 4
                                            visible: bitMapToggleBtn.expanded
                                            clip: true
                                            radius: 8
                                            color: (colors.background || "#1e1e2e") + "C0"
                                            border.color: (colors.border || "#334155") + "60"
                                            border.width: 1

                                            Behavior on Layout.preferredHeight {
                                                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                                            }

                                            Column {
                                                id: bitMapContent
                                                anchors.left: parent.left; anchors.right: parent.right
                                                anchors.top: parent.top
                                                anchors.margins: 8
                                                spacing: 3

                                                property int activeFieldIdx: model.index
                                                property var bmData: panel.bitMapData

                                                // Header
                                                Row {
                                                    spacing: 6
                                                    Text {
                                                        text: "⊞ BIT MAP"
                                                        color: colors.accent || "#06b6d4"
                                                        font.pixelSize: 10; font.bold: true; font.family: "Consolas"
                                                    }
                                                    Text {
                                                        text: "— " + model.name
                                                        color: colors.textSecondary || "#94a3b8"
                                                        font.pixelSize: 10; font.family: "Consolas"
                                                    }
                                                }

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

                                                                width: Math.max(12, (bitMapPanel.width - 90) / 16)
                                                                height: 16
                                                                radius: 2

                                                                color: isReserved ? "#33333380"
                                                                     : isActiveField ? fieldColor + "90"
                                                                     : fieldColor + "35"
                                                                border.color: isActiveField ? fieldColor : "transparent"
                                                                border.width: isActiveField ? 1.5 : 0

                                                                // Subtle pulse for active field
                                                                SequentialAnimation on opacity {
                                                                    running: bitCell.isActiveField
                                                                    loops: Animation.Infinite
                                                                    NumberAnimation { to: 0.75; duration: 800; easing.type: Easing.InOutSine }
                                                                    NumberAnimation { to: 1.0; duration: 800; easing.type: Easing.InOutSine }
                                                                }

                                                                Text {
                                                                    anchors.centerIn: parent
                                                                    text: bitCell.modelData.value.toString()
                                                                    color: bitCell.isActiveField ? "#ffffff"
                                                                         : bitCell.isReserved ? "#666666"
                                                                         : "#e0e0e0"
                                                                    font.pixelSize: 8; font.family: "Consolas"; font.bold: bitCell.isActiveField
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
                                                                            color: bitCell.fieldColor
                                                                            font.pixelSize: 11; font.bold: true; font.family: "Consolas"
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
                                            }
                                        }
                                    }
                                }

                                Item { height: 8 }
                            }
                        }

                        // ── TAB 1: Raw Log Viewer ──
                        Item {
                            id: rawLogViewer
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: bus1553Container.currentTab === 1

                            property int targetLine: bus1553Container.rawLogTargetLine

                            function syncToHK() {
                                if (panel.hkIndex >= 0 && panel.hkCount > 0) {
                                    var ctx = graphManager.getRawLogContext(panel.graphId, panel.hkIndex)
                                    bus1553Container.rawLogTotalLines = ctx.total_lines
                                    bus1553Container.rawLogTargetLine = ctx.record_line
                                    rawLogListView.positionViewAtIndex(Math.max(0, ctx.record_line - 2), ListView.Beginning)
                                }
                            }

                            onTargetLineChanged: {
                                if (visible) {
                                    rawLogListView.positionViewAtIndex(Math.max(0, targetLine - 2), ListView.Beginning)
                                }
                            }

                            // Header bar with line info
                            Rectangle {
                                id: rawLogHeader
                                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                                height: 32; radius: 4
                                color: colors.surface || "#282840"

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                    spacing: 8

                                    Image {
                                        source: iconSource("fa5s.file-code", colors.accent || "#06b6d4", 13)
                                        sourceSize: Qt.size(13, 13); smooth: true
                                    }
                                    Text {
                                        text: tr("tab_raw_log")
                                        color: colors.text || "#e2e8f0"
                                        font.pixelSize: 13; font.bold: true
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: tr("raw_line") + " " + (bus1553Container.rawLogTargetLine + 1) + " / " + bus1553Container.rawLogTotalLines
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

                            // Raw log body
                            ListView {
                                id: rawLogListView
                                anchors.left: parent.left; anchors.right: parent.right
                                anchors.top: rawLogHeader.bottom; anchors.topMargin: 2
                                anchors.bottom: parent.bottom
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                model: bus1553Container.rawLogTotalLines
                                cacheBuffer: 2000

                                delegate: Rectangle {
                                    id: rawLineDelegate
                                    required property int index
                                    width: rawLogListView.width
                                    height: 20

                                    // Lazy-load line data
                                    property var lineData: null
                                    property bool isTarget: index === bus1553Container.rawLogTargetLine
                                    property bool isHK: lineData ? lineData.is_hk : false
                                    property bool isRecStart: lineData ? lineData.is_record_start : false

                                    color: isTarget ? (colors.accent || "#06b6d4") + "30"
                                         : isHK && isRecStart ? (colors.accent || "#06b6d4") + "10"
                                         : isRecStart ? (colors.surface || "#282840") + "60"
                                         : "transparent"

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: {
                                            bus1553Container.rawLogTargetLine = index;
                                            // Buscar el HK index correspondiente a esta línea
                                            var hkIdx = graphManager.getHKIndexFromRawLine(panel.graphId, index);
                                            if (hkIdx >= 0) {
                                                panel.hkIndex = hkIdx;
                                                // Sincronizar la vista principal
                                                if (typeof panel.loadHKSnapshot === "function") {
                                                    panel.loadHKSnapshot(hkIdx);
                                                }
                                            }
                                        }
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    Component.onCompleted: {
                                        var lines = graphManager.getRawLogPage(panel.graphId, index, 1)
                                        if (lines.length > 0) lineData = lines[0]
                                    }

                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                                        spacing: 8

                                        // Line number
                                        Text {
                                            text: (index + 1).toString()
                                            color: rawLineDelegate.isTarget ? (colors.accent || "#06b6d4")
                                                 : (colors.textSecondary || "#94a3b8") + "80"
                                            font.pixelSize: 11; font.family: "Consolas"
                                            Layout.preferredWidth: 50
                                            horizontalAlignment: Text.AlignRight
                                        }

                                        // Separator
                                        Rectangle {
                                            width: 1; Layout.fillHeight: true
                                            Layout.topMargin: 3; Layout.bottomMargin: 3
                                            color: (colors.border || "#334155") + "60"
                                        }

                                        // HK indicator
                                        Rectangle {
                                            width: 6; height: 6; radius: 3
                                            color: rawLineDelegate.isHK && rawLineDelegate.isRecStart
                                                   ? (colors.accent || "#06b6d4")
                                                   : "transparent"
                                            Layout.alignment: Qt.AlignVCenter
                                        }

                                        // Line text
                                        Text {
                                            text: rawLineDelegate.lineData ? rawLineDelegate.lineData.text : ""
                                            color: rawLineDelegate.isTarget ? (colors.text || "#e2e8f0")
                                                 : rawLineDelegate.isRecStart ? (colors.text || "#e2e8f0")
                                                 : (colors.textSecondary || "#94a3b8")
                                            font.pixelSize: 11; font.family: "Consolas"
                                            font.bold: rawLineDelegate.isTarget || rawLineDelegate.isRecStart
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Target line indicator bar
                                    Rectangle {
                                        visible: rawLineDelegate.isTarget
                                        anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                        width: 3; radius: 1
                                        color: colors.accent || "#06b6d4"
                                    }
                                }

                                ScrollBar.vertical: ScrollBar {
                                    policy: ScrollBar.AsNeeded
                                    contentItem: Rectangle { implicitWidth: 4; radius: 2; color: colors.textSecondary || "#94a3b8"; opacity: 0.4 }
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
            currentContent = notesManager.readNote(note.filename)
            noteEditArea.text = currentContent
            dirty = false
            isNewNote = forceNew === true
            // Existing notes open in preview, new notes in split
            viewMode = isNewNote ? "split" : "preview"
            updatePreview()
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

                    // View mode buttons
                    Row {
                        spacing: 4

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

                    // Save button
                    Rectangle {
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
                                        source: iconSource("fa5s.file-alt",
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

                            Flickable {
                                id: previewFlickable
                                anchors.fill: parent
                                anchors.margins: 16
                                contentHeight: notePreview.implicitHeight
                                clip: true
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
    Dialog {
        id: statsDialog
        title: tr("stats_title")
        anchors.centerIn: parent
        width: 380
        height: Math.min(statsDialogBody.implicitHeight + 160, root.height * 0.8)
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
}
