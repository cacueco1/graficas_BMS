# -*- coding: utf-8 -*-
"""
Graph Viewer Application - Main Entry Point
Modern application with QML UI, PyQtGraph, i18n, and theming.
"""

import sys
import os

# Ensure src is in path
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, BASE_DIR)

# Set QML style before creating QApplication
os.environ["QT_QUICK_CONTROLS_STYLE"] = "Basic"

from PySide6.QtWidgets import QApplication
from PySide6.QtQml import QQmlApplicationEngine, qmlRegisterType
from PySide6.QtCore import QUrl, QCoreApplication

from src.managers.settings_manager import SettingsManager
from src.managers.graph_manager import GraphManager
from src.managers.theme_manager import ThemeManager
from src.managers.translation_manager import TranslationManager
from src.graph_widget_provider import GraphWidgetProvider, GraphImageProvider
from src.icon_provider import IconProvider


def main():
    QCoreApplication.setOrganizationName("GraphViewer")
    QCoreApplication.setApplicationName("Graph Viewer")

    app = QApplication(sys.argv)

    # Initialize managers
    data_dir = os.path.join(BASE_DIR, "data")
    logs_dir = os.path.join(BASE_DIR, "logs")

    settings_mgr = SettingsManager(data_dir)
    theme_mgr = ThemeManager(settings_mgr)
    translation_mgr = TranslationManager(settings_mgr)
    graph_mgr = GraphManager(settings_mgr, logs_dir)
    graph_widget_provider = GraphWidgetProvider(graph_mgr)

    engine = QQmlApplicationEngine()

    # Register QtAwesome icon provider
    icon_provider = IconProvider()
    engine.addImageProvider("icons", icon_provider)

    # Register graph image provider
    graph_image_provider = GraphImageProvider(graph_mgr)
    engine.addImageProvider("graphs", graph_image_provider)

    # Expose to QML
    ctx = engine.rootContext()
    ctx.setContextProperty("settingsManager", settings_mgr)
    ctx.setContextProperty("themeManager", theme_mgr)
    ctx.setContextProperty("translationManager", translation_mgr)
    ctx.setContextProperty("graphManager", graph_mgr)
    ctx.setContextProperty("graphWidgetProvider", graph_widget_provider)

    qml_path = os.path.join(BASE_DIR, "src", "qml", "Main.qml")
    engine.load(QUrl.fromLocalFile(qml_path))

    if not engine.rootObjects():
        print("Error: Could not load QML file")
        sys.exit(-1)

    sys.exit(app.exec())


if __name__ == "__main__":
    main()
