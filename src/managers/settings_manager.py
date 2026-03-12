# -*- coding: utf-8 -*-
"""Settings Manager - Persists application settings to JSON."""

import json
import os
from PySide6.QtCore import QObject, Signal, Slot, Property


class SettingsManager(QObject):
    languageChanged = Signal()
    themeChanged = Signal()
    graphsChanged = Signal()
    accentColorChanged = Signal()

    def __init__(self, data_dir: str, parent=None):
        super().__init__(parent)
        self._data_dir = data_dir
        self._settings_file = os.path.join(data_dir, "settings.json")
        os.makedirs(data_dir, exist_ok=True)
        self._data = self._load()

    def _load(self) -> dict:
        if os.path.exists(self._settings_file):
            try:
                with open(self._settings_file, "r", encoding="utf-8") as f:
                    return json.load(f)
            except Exception:
                pass
        return {"language": "es", "theme": "dark", "graphs": []}

    def _save(self):
        with open(self._settings_file, "w", encoding="utf-8") as f:
            json.dump(self._data, f, indent=4, ensure_ascii=False)

    # --- Language ---
    @Slot(result=str)
    def getLanguage(self):
        return self._data.get("language", "es")

    @Slot(str)
    def setLanguage(self, lang: str):
        if self._data.get("language") != lang:
            self._data["language"] = lang
            self._save()
            self.languageChanged.emit()

    language = Property(str, getLanguage, setLanguage, notify=languageChanged)

    # --- Theme ---
    @Slot(result=str)
    def getTheme(self):
        return self._data.get("theme", "dark")

    @Slot(str)
    def setTheme(self, theme: str):
        if self._data.get("theme") != theme:
            self._data["theme"] = theme
            self._save()
            self.themeChanged.emit()

    theme = Property(str, getTheme, setTheme, notify=themeChanged)

    # --- Graphs list ---
    @Slot(result="QVariantList")
    def getGraphs(self):
        return self._data.get("graphs", [])

    @Slot(str)
    def addGraph(self, graph_id: str):
        graphs = self._data.get("graphs", [])
        if graph_id not in graphs:
            graphs.append(graph_id)
            self._data["graphs"] = graphs
            self._save()
            self.graphsChanged.emit()

    @Slot(str)
    def removeGraph(self, graph_id: str):
        graphs = self._data.get("graphs", [])
        if graph_id in graphs:
            graphs.remove(graph_id)
            self._data["graphs"] = graphs
            self._save()
            self.graphsChanged.emit()

    graphs = Property("QVariantList", getGraphs, notify=graphsChanged)

    # --- Accent color ---
    @Slot(result=str)
    def getAccentColor(self):
        return self._data.get("accentColor", "#7c3aed")

    @Slot(str)
    def setAccentColor(self, color: str):
        if self._data.get("accentColor") != color:
            self._data["accentColor"] = color
            self._save()
            self.accentColorChanged.emit()

    accentColor = Property(str, getAccentColor, setAccentColor, notify=accentColorChanged)
