# -*- coding: utf-8 -*-
"""
GRAPS_LOGS_BMS - Graph Viewer Application
Modern application with QML UI, PyQtGraph, i18n, and theming.
"""

import sys
import os

# When frozen by PyInstaller:
#   _MEIPASS  = temp dir with bundled resources (src/, etc.)
#   EXE_DIR   = folder where the .exe lives  (logs/ and data/ live here)
# When running from source:
#   both point to the project root.
if getattr(sys, "frozen", False):
    BASE_DIR = sys._MEIPASS                          # bundled resources
    EXE_DIR = os.path.dirname(sys.executable)        # .exe location
else:
    BASE_DIR = os.path.dirname(os.path.abspath(__file__))
    EXE_DIR = BASE_DIR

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
from src.managers.notes_manager import NotesManager
from src.managers.bms_manager import BmsManager
from src.graph_widget_provider import (
    GraphWidgetProvider,
    GraphImageProvider,
    BmsGraphProvider,
)
from src.icon_provider import IconProvider


def main():
    QCoreApplication.setOrganizationName("GraphViewer")
    QCoreApplication.setApplicationName("GRAPS_LOGS_BMS")

    app = QApplication(sys.argv)

    # data/ and logs/ live next to the .exe so users can access logs
    data_dir = os.path.join(EXE_DIR, "data")
    logs_dir = os.path.join(EXE_DIR, "logs")

    settings_mgr = SettingsManager(data_dir)
    theme_mgr = ThemeManager(settings_mgr)
    translation_mgr = TranslationManager(settings_mgr)
    graph_mgr = GraphManager(settings_mgr, logs_dir)
    bms_mgr = BmsManager()
    bms_graph_provider = BmsGraphProvider()
    notes_dir = os.path.join(EXE_DIR, "notes")
    notes_mgr = NotesManager(notes_dir)
    graph_widget_provider = GraphWidgetProvider(graph_mgr)

    engine = QQmlApplicationEngine()

    # Register QtAwesome icon provider
    icon_provider = IconProvider()
    engine.addImageProvider("icons", icon_provider)

    # Register graph image provider
    graph_image_provider = GraphImageProvider(graph_mgr)
    engine.addImageProvider("graphs", graph_image_provider)
    engine.addImageProvider("bmsgraphs", bms_graph_provider.createImageProvider())

    # Expose to QML
    ctx = engine.rootContext()
    ctx.setContextProperty("settingsManager", settings_mgr)
    ctx.setContextProperty("themeManager", theme_mgr)
    ctx.setContextProperty("translationManager", translation_mgr)
    ctx.setContextProperty("graphManager", graph_mgr)
    ctx.setContextProperty("bmsManager", bms_mgr)
    ctx.setContextProperty("bmsGraphProvider", bms_graph_provider)
    ctx.setContextProperty("notesManager", notes_mgr)
    ctx.setContextProperty("graphWidgetProvider", graph_widget_provider)

    qml_path = os.path.join(BASE_DIR, "src", "qml", "Main.qml")
    engine.load(QUrl.fromLocalFile(qml_path))

    if not engine.rootObjects():
        print("Error: Could not load QML file")
        sys.exit(-1)

    sys.exit(app.exec())


if __name__ == "__main__":
    main()
