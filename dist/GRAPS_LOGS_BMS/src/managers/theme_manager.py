# -*- coding: utf-8 -*-
"""Theme Manager - Provides light/dark color palettes to QML."""

from PySide6.QtCore import QObject, Signal, Slot, Property
from src.managers.settings_manager import SettingsManager


THEMES = {
    "dark": {
        "background": "#1e1e2e",
        "surface": "#282840",
        "sidebar": "#1a1a2e",
        "primary": "#7c3aed",
        "primaryLight": "#a78bfa",
        "text": "#e2e8f0",
        "textSecondary": "#94a3b8",
        "border": "#334155",
        "hover": "#334155",
        "accent": "#06b6d4",
        "danger": "#ef4444",
        "success": "#22c55e",
        "graphBg": "#0f172a",
        "graphGrid": "#1e293b",
    },
    "light": {
        "background": "#f8fafc",
        "surface": "#ffffff",
        "sidebar": "#f1f5f9",
        "primary": "#7c3aed",
        "primaryLight": "#c4b5fd",
        "text": "#1e293b",
        "textSecondary": "#64748b",
        "border": "#e2e8f0",
        "hover": "#e2e8f0",
        "accent": "#0891b2",
        "danger": "#dc2626",
        "success": "#16a34a",
        "graphBg": "#ffffff",
        "graphGrid": "#e2e8f0",
    },
}


# Lighter variants for each accent
_PRIMARY_LIGHT = {
    "#7c3aed": "#a78bfa", "#3b82f6": "#93bbfd", "#06b6d4": "#67e8f9",
    "#10b981": "#6ee7b7", "#ef4444": "#fca5a5", "#ec4899": "#f9a8d4",
    "#f59e0b": "#fcd34d", "#6366f1": "#a5b4fc",
}


class ThemeManager(QObject):
    themeChanged = Signal()

    def __init__(self, settings: SettingsManager, parent=None):
        super().__init__(parent)
        self._settings = settings
        self._settings.themeChanged.connect(self.themeChanged.emit)
        self._settings.accentColorChanged.connect(self.themeChanged.emit)

    @Slot(result=str)
    def currentTheme(self):
        return self._settings.getTheme()

    @Slot(str, result=str)
    def color(self, key: str) -> str:
        theme = self._settings.getTheme()
        return THEMES.get(theme, THEMES["dark"]).get(key, "#000000")

    @Slot()
    def toggle(self):
        current = self._settings.getTheme()
        new_theme = "light" if current == "dark" else "dark"
        self._settings.setTheme(new_theme)

    @Slot(result=bool)
    def isDark(self):
        return self._settings.getTheme() == "dark"

    # Expose all colors as a single variant map for QML
    @Slot(result="QVariantMap")
    def colors(self):
        theme = self._settings.getTheme()
        base = dict(THEMES.get(theme, THEMES["dark"]))
        accent = self._settings.getAccentColor()
        base["primary"] = accent
        base["primaryLight"] = _PRIMARY_LIGHT.get(accent, accent)
        return base
