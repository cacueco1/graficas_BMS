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
    title: translationManager.t("app_title")

    // ── Reactive theme colors ──
    property var colors: themeManager.colors()
    property string currentGraphId: ""
    property int sidebarWidth: 280

    Connections {
        target: themeManager
        function onThemeChanged() { colors = themeManager.colors() }
    }
    Connections {
        target: translationManager
        function onLanguageChanged() { root.title = translationManager.t("app_title"); refreshSidebar() }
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

    // ── Background ──
    color: colors.background

    // ── Main Layout ──
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ═══════════════════════════════════════════
        //  LEFT SIDEBAR
        // ═══════════════════════════════════════════
        Rectangle {
            Layout.preferredWidth: sidebarWidth
            Layout.fillHeight: true
            color: colors.sidebar
            z: 1

            // Subtle right border
            Rectangle {
                width: 1
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                color: colors.border
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 0
                spacing: 0

                // ── App Header ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 64
                    color: colors.primary

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 10

                        Text {
                            text: "📊"
                            font.pixelSize: 24
                        }
                        Text {
                            text: translationManager.t("app_title")
                            color: "#ffffff"
                            font.pixelSize: 18
                            font.bold: true
                            Layout.fillWidth: true
                        }
                    }
                }

                // ── Graphs Section Header ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    color: "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            text: "📈 " + translationManager.t("graphs")
                            color: colors.textSecondary
                            font.pixelSize: 12
                            font.bold: true
                            font.capitalization: Font.AllUppercase
                            Layout.fillWidth: true
                            verticalAlignment: Text.AlignVCenter
                        }

                        // Add Graph Button
                        Rectangle {
                            width: 32; height: 32
                            radius: 8
                            color: addBtnArea.containsMouse ? colors.primary : colors.hover
                            Behavior on color { ColorAnimation { duration: 150 } }

                            Text {
                                anchors.centerIn: parent
                                text: "+"
                                color: addBtnArea.containsMouse ? "#ffffff" : colors.text
                                font.pixelSize: 20
                                font.bold: true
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
                            if (model.id === currentGraphId) return Qt.rgba(
                                parseInt(colors.primary.substr(1,2),16)/255,
                                parseInt(colors.primary.substr(3,2),16)/255,
                                parseInt(colors.primary.substr(5,2),16)/255, 0.15)
                            if (graphItemArea.containsMouse) return colors.hover
                            return "transparent"
                        }
                        Behavior on color { ColorAnimation { duration: 120 } }

                        // Active indicator bar
                        Rectangle {
                            width: 3
                            height: parent.height
                            color: model.id === currentGraphId ? colors.primary : "transparent"
                            anchors.left: parent.left
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 12
                            spacing: 10

                            // Graph icon
                            Rectangle {
                                width: 36; height: 36
                                radius: 8
                                color: Qt.rgba(
                                    parseInt(colors.accent.substr(1,2),16)/255,
                                    parseInt(colors.accent.substr(3,2),16)/255,
                                    parseInt(colors.accent.substr(5,2),16)/255, 0.15)

                                Text {
                                    anchors.centerIn: parent
                                    text: "📊"
                                    font.pixelSize: 16
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: model.name
                                    color: colors.text
                                    font.pixelSize: 14
                                    font.weight: model.id === currentGraphId ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: model.log_file ? model.log_file.split("/").pop().split("\\").pop() : ""
                                    color: colors.textSecondary
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            // Delete button
                            Rectangle {
                                width: 28; height: 28
                                radius: 6
                                color: delArea.containsMouse ? colors.danger : "transparent"
                                visible: graphItemArea.containsMouse || model.id === currentGraphId
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    color: delArea.containsMouse ? "#ffffff" : colors.textSecondary
                                    font.pixelSize: 12
                                }

                                MouseArea {
                                    id: delArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        graphManager.removeGraph(model.id)
                                        if (currentGraphId === model.id) currentGraphId = ""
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
                            onClicked: {
                                currentGraphId = model.id
                            }
                        }
                    }

                    // Empty state
                    Text {
                        anchors.centerIn: parent
                        text: translationManager.t("no_graphs")
                        color: colors.textSecondary
                        font.pixelSize: 13
                        visible: graphListModel.count === 0
                    }
                }

                // ── Separator ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: colors.border
                }

                // ── Settings Button ──
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 56
                    color: settingsArea.containsMouse ? colors.hover : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 12

                        Text {
                            text: "⚙️"
                            font.pixelSize: 20
                        }
                        Text {
                            text: translationManager.t("settings")
                            color: colors.text
                            font.pixelSize: 14
                            Layout.fillWidth: true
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
            }
        }

        // ═══════════════════════════════════════════
        //  MAIN CONTENT AREA
        // ═══════════════════════════════════════════
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: colors.background

            // Placeholder when no graph selected
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 16
                visible: currentGraphId === ""

                Text {
                    text: "📊"
                    font.pixelSize: 64
                    Layout.alignment: Qt.AlignHCenter
                    opacity: 0.5
                }
                Text {
                    text: translationManager.t("graph_placeholder")
                    color: colors.textSecondary
                    font.pixelSize: 18
                    Layout.alignment: Qt.AlignHCenter
                }
            }

            // Graph display area
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 24
                spacing: 16
                visible: currentGraphId !== ""

                // Title bar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 56
                    radius: 12
                    color: colors.surface

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 20
                        anchors.rightMargin: 20
                        spacing: 12

                        Text {
                            text: "📊"
                            font.pixelSize: 20
                        }

                        Text {
                            id: graphTitleText
                            text: {
                                if (currentGraphId === "") return ""
                                var meta = graphManager.getGraphMeta(currentGraphId)
                                return meta.name || currentGraphId
                            }
                            color: colors.text
                            font.pixelSize: 18
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        // Refresh button
                        Rectangle {
                            width: 36; height: 36
                            radius: 8
                            color: refreshArea.containsMouse ? colors.hover : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "🔄"
                                font.pixelSize: 16
                            }
                            MouseArea {
                                id: refreshArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: graphImage.reload()
                            }
                        }
                    }
                }

                // Graph image
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 12
                    color: colors.surface
                    clip: true

                    Image {
                        id: graphImage
                        anchors.fill: parent
                        anchors.margins: 12
                        fillMode: Image.PreserveAspectFit
                        cache: false

                        function reload() {
                            if (currentGraphId === "") { source = ""; return }
                            var meta = graphManager.getGraphMeta(currentGraphId)
                            var src = graphWidgetProvider.renderGraph(
                                currentGraphId,
                                colors.graphBg,
                                colors.graphGrid,
                                colors.accent,
                                colors.text,
                                meta.name || ""
                            )
                            source = src
                            var err = graphWidgetProvider.getGraphError(currentGraphId)
                            errorText.text = err
                            errorBg.visible = (err !== "")
                        }

                        Component.onCompleted: reload()
                    }

                    // Error overlay
                    Rectangle {
                        id: errorBg
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottomMargin: 16
                        width: errorText.implicitWidth + 24
                        height: errorText.implicitHeight + 16
                        radius: 6
                        color: Qt.rgba(0,0,0,0.5)
                        visible: false

                        Text {
                            id: errorText
                            anchors.centerIn: parent
                            color: colors.danger
                            font.pixelSize: 13
                        }
                    }

                    // Reload when graph changes
                    Connections {
                        target: root
                        function onCurrentGraphIdChanged() { graphImage.reload() }
                    }
                    Connections {
                        target: themeManager
                        function onThemeChanged() { graphImage.reload() }
                    }
                }
            }
        }
    }

    // ═══════════════════════════════════════════
    //  SETTINGS DRAWER (slides from left)
    // ═══════════════════════════════════════════
    Drawer {
        id: settingsDrawer
        width: 360
        height: root.height
        edge: Qt.LeftEdge

        background: Rectangle {
            color: colors.surface
            Rectangle {
                width: 1
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                color: colors.border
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
                Text {
                    text: "⚙️"
                    font.pixelSize: 28
                }
                Text {
                    text: translationManager.t("settings")
                    color: colors.text
                    font.pixelSize: 22
                    font.bold: true
                    Layout.fillWidth: true
                }
                Rectangle {
                    width: 36; height: 36
                    radius: 8
                    color: closeSettingsArea.containsMouse ? colors.hover : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: colors.text
                        font.pixelSize: 16
                    }
                    MouseArea {
                        id: closeSettingsArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: settingsDrawer.close()
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: colors.border }

            // ── Theme Setting ──
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12

                Text {
                    text: translationManager.t("theme")
                    color: colors.textSecondary
                    font.pixelSize: 12
                    font.bold: true
                    font.capitalization: Font.AllUppercase
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    // Dark mode button
                    Rectangle {
                        Layout.fillWidth: true
                        height: 48
                        radius: 10
                        color: themeManager.isDark() ? colors.primary : colors.hover
                        Behavior on color { ColorAnimation { duration: 200 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            Text { text: "🌙"; font.pixelSize: 16 }
                            Text {
                                text: translationManager.t("dark_mode")
                                color: themeManager.isDark() ? "#ffffff" : colors.text
                                font.pixelSize: 13
                                font.weight: themeManager.isDark() ? Font.Bold : Font.Normal
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsManager.setTheme("dark")
                        }
                    }

                    // Light mode button
                    Rectangle {
                        Layout.fillWidth: true
                        height: 48
                        radius: 10
                        color: !themeManager.isDark() ? colors.primary : colors.hover
                        Behavior on color { ColorAnimation { duration: 200 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            Text { text: "☀️"; font.pixelSize: 16 }
                            Text {
                                text: translationManager.t("light_mode")
                                color: !themeManager.isDark() ? "#ffffff" : colors.text
                                font.pixelSize: 13
                                font.weight: !themeManager.isDark() ? Font.Bold : Font.Normal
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

            // ── Language Setting ──
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12

                Text {
                    text: translationManager.t("language")
                    color: colors.textSecondary
                    font.pixelSize: 12
                    font.bold: true
                    font.capitalization: Font.AllUppercase
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.fillWidth: true
                        height: 48
                        radius: 10
                        color: translationManager.currentLanguage() === "es" ? colors.primary : colors.hover
                        Behavior on color { ColorAnimation { duration: 200 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            Text { text: "🇪🇸"; font.pixelSize: 16 }
                            Text {
                                text: translationManager.t("spanish")
                                color: translationManager.currentLanguage() === "es" ? "#ffffff" : colors.text
                                font.pixelSize: 13
                                font.weight: translationManager.currentLanguage() === "es" ? Font.Bold : Font.Normal
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: translationManager.setLanguage("es")
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 48
                        radius: 10
                        color: translationManager.currentLanguage() === "en" ? colors.primary : colors.hover
                        Behavior on color { ColorAnimation { duration: 200 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            Text { text: "🇬🇧"; font.pixelSize: 16 }
                            Text {
                                text: translationManager.t("english")
                                color: translationManager.currentLanguage() === "en" ? "#ffffff" : colors.text
                                font.pixelSize: 13
                                font.weight: translationManager.currentLanguage() === "en" ? Font.Bold : Font.Normal
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: translationManager.setLanguage("en")
                        }
                    }
                }
            }

            // Spacer
            Item { Layout.fillHeight: true }
        }
    }

    // ═══════════════════════════════════════════
    //  ADD GRAPH DIALOG
    // ═══════════════════════════════════════════
    Dialog {
        id: addGraphDialog
        title: translationManager.t("add_graph")
        anchors.centerIn: parent
        width: 420
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel

        background: Rectangle {
            color: colors.surface
            radius: 16
            border.color: colors.border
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
                Text { text: "📊"; font.pixelSize: 22 }
                Text {
                    text: translationManager.t("add_graph")
                    color: colors.text
                    font.pixelSize: 18
                    font.bold: true
                    Layout.fillWidth: true
                }
            }
        }

        contentItem: ColumnLayout {
            spacing: 16

            // Graph name
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: translationManager.t("graph_name")
                    color: colors.textSecondary
                    font.pixelSize: 12
                }
                TextField {
                    id: graphNameField
                    Layout.fillWidth: true
                    placeholderText: translationManager.t("graph_name") + "..."
                    color: colors.text
                    font.pixelSize: 14
                    background: Rectangle {
                        radius: 8
                        color: colors.background
                        border.color: graphNameField.activeFocus ? colors.primary : colors.border
                        border.width: graphNameField.activeFocus ? 2 : 1
                        Behavior on border.color { ColorAnimation { duration: 150 } }
                    }
                    padding: 12
                }
            }

            // Log file selector
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: translationManager.t("log_file")
                    color: colors.textSecondary
                    font.pixelSize: 12
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    TextField {
                        id: logFileField
                        Layout.fillWidth: true
                        readOnly: true
                        placeholderText: translationManager.t("select_log") + "..."
                        color: colors.text
                        font.pixelSize: 13
                        background: Rectangle {
                            radius: 8
                            color: colors.background
                            border.color: colors.border
                        }
                        padding: 12
                    }

                    Rectangle {
                        width: 48; height: 44
                        radius: 8
                        color: browseArea.containsMouse ? colors.primary : colors.hover
                        Behavior on color { ColorAnimation { duration: 150 } }

                        Text {
                            anchors.centerIn: parent
                            text: "📁"
                            font.pixelSize: 18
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
                var gid = graphManager.addGraph(name, logFile)
                currentGraphId = gid
            }
            graphNameField.text = ""
            logFileField.text = ""
        }

        onRejected: {
            graphNameField.text = ""
            logFileField.text = ""
        }
    }

    FileDialog {
        id: fileDialog
        title: translationManager.t("select_log")
        nameFilters: ["Log files (*.log *.csv *.txt)", "All files (*)"]
        currentFolder: "file:///" + graphManager.logsDirectory()
        onAccepted: {
            var path = selectedFile.toString()
            // Remove file:/// prefix and handle Windows paths
            if (Qt.platform.os === "windows") {
                path = path.replace("file:///", "")
            } else {
                path = path.replace("file://", "")
            }
            logFileField.text = decodeURIComponent(path)
        }
    }
}
