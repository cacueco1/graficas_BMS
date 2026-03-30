# -*- coding: utf-8 -*-
"""
Icon Provider - Uses QtAwesome to generate icons for QML.
Icons are served via QQuickImageProvider so QML can use:
    Image { source: "image://icons/fa5s.chart-bar/#ffffff/32" }
Format: image://icons/{icon_name}/{color}/{size}
"""

import qtawesome as qta
from PySide6.QtQuick import QQuickImageProvider
from PySide6.QtGui import QPixmap, QImage
from PySide6.QtCore import QSize


class IconProvider(QQuickImageProvider):
    """Provides QtAwesome icons to QML via image:// protocol."""

    def __init__(self):
        super().__init__(QQuickImageProvider.Pixmap)

    def requestPixmap(self, id_str: str, size: QSize, requestedSize: QSize):
        """
        id_str format: "icon_name/color/size"
        e.g. "fa5s.chart-bar/ffffff/32"
        """
        parts = id_str.split("/")
        icon_name = parts[0] if len(parts) > 0 else "fa5s.question"
        color = "#" + parts[1] if len(parts) > 1 else "#ffffff"
        icon_size = int(parts[2]) if len(parts) > 2 else 24

        if requestedSize.isValid() and requestedSize.width() > 0:
            icon_size = requestedSize.width()

        try:
            icon = qta.icon(icon_name, color=color)
            pixmap = icon.pixmap(icon_size, icon_size)
        except Exception:
            # Fallback to a generic icon
            icon = qta.icon("fa5s.question-circle", color=color)
            pixmap = icon.pixmap(icon_size, icon_size)

        return pixmap
