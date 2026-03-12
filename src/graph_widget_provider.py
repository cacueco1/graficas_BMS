# -*- coding: utf-8 -*-
"""
GraphWidgetProvider - Creates PyQtGraph widgets and exposes them to QML
via QQuickPaintedItem or QQuickWidget embedding.
We use a helper that generates graph images as base64 for QML Image display.
"""

import io
import base64
import numpy as np
from PySide6.QtCore import QObject, Slot
from PySide6.QtGui import QImage, QColor
import pyqtgraph as pg
from pyqtgraph.exporters import ImageExporter
from src.managers.graph_manager import GraphManager


class GraphWidgetProvider(QObject):
    """Generates graph images from log data for display in QML."""

    def __init__(self, graph_manager: GraphManager, parent=None):
        super().__init__(parent)
        self._graph_manager = graph_manager

    @Slot(str, str, str, str, str, str, result=str)
    def renderGraph(self, graph_id: str, bg_color: str, grid_color: str,
                    line_color: str, text_color: str, title: str) -> str:
        """
        Render a graph to a base64-encoded PNG image.
        Returns a data URI string for use in QML Image source.
        """
        data = self._graph_manager.loadGraphData(graph_id)
        x = data.get("x", [])
        y = data.get("y", [])

        # Create off-screen plot
        pg.setConfigOptions(antialias=True)
        pw = pg.PlotWidget()
        pw.setBackground(bg_color)
        pw.setTitle(title, color=text_color, size="14pt")
        pw.getAxis("bottom").setPen(pg.mkPen(color=text_color))
        pw.getAxis("left").setPen(pg.mkPen(color=text_color))
        pw.getAxis("bottom").setTextPen(pg.mkPen(color=text_color))
        pw.getAxis("left").setTextPen(pg.mkPen(color=text_color))
        pw.showGrid(x=True, y=True, alpha=0.3)

        if x and y:
            pen = pg.mkPen(color=line_color, width=2)
            pw.plot(x, y, pen=pen)
        else:
            # Show placeholder with sample data
            sample_x = np.linspace(0, 10, 100)
            sample_y = np.sin(sample_x)
            pen = pg.mkPen(color=line_color, width=2, style=2)  # dashed
            pw.plot(sample_x, sample_y, pen=pen)

        pw.resize(800, 500)

        # Render to image
        try:
            exporter = ImageExporter(pw.plotItem)
            exporter.parameters()["width"] = 800
            img: QImage = exporter.export(toBytes=True)
            
            # Convert QImage to base64
            buf = io.BytesIO()
            img.save(buf, "PNG")  # type: ignore
            buf.seek(0)
            b64 = base64.b64encode(buf.read()).decode("ascii")
            return f"data:image/png;base64,{b64}"
        except Exception as e:
            print(f"Graph render error: {e}")
            return ""

    @Slot(str, result=str)
    def getGraphError(self, graph_id: str) -> str:
        data = self._graph_manager.loadGraphData(graph_id)
        return data.get("error", "")
