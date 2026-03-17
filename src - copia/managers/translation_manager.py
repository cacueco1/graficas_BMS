# -*- coding: utf-8 -*-
"""Translation Manager - English/Spanish i18n support."""

from PySide6.QtCore import QObject, Signal, Slot, Property
from src.managers.settings_manager import SettingsManager
from src.i18n.translations import TRANSLATIONS


class TranslationManager(QObject):
    languageChanged = Signal()

    def __init__(self, settings: SettingsManager, parent=None):
        super().__init__(parent)
        self._settings = settings
        self._settings.languageChanged.connect(self.languageChanged.emit)

    @Slot(str, result=str)
    def t(self, key: str) -> str:
        """Translate a key to the current language."""
        lang = self._settings.getLanguage()
        return TRANSLATIONS.get(lang, TRANSLATIONS["es"]).get(key, key)

    @Slot(result=str)
    def currentLanguage(self):
        return self._settings.getLanguage()

    @Slot(str)
    def setLanguage(self, lang: str):
        self._settings.setLanguage(lang)

    @Slot()
    def toggleLanguage(self):
        current = self._settings.getLanguage()
        new_lang = "en" if current == "es" else "es"
        self._settings.setLanguage(new_lang)
