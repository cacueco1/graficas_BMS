# -*- coding: utf-8 -*-
"""
GraphWidgetProvider - Renders PyQtGraph charts and serves them to QML
via QQuickImageProvider (image://graphs/... protocol).
Also exposes export, stats, clipboard, tooltip, and combined-graph slots.
Supports: zoom (xmin/xmax/ymin/ymax), graph types (line, scatter, line+dots,
bar, area, step, moving_avg, trend), and nearest-point lookup.
"""

import json
import os
import html
import numpy as np
from PySide6.QtCore import QObject, Slot, QSize, Qt
from PySide6.QtGui import QImage, QPixmap, QGuiApplication
from PySide6.QtQuick import QQuickImageProvider
import pyqtgraph as pg
from pyqtgraph.exporters import ImageExporter
from src.managers.graph_manager import GraphManager

# Distinct line colors for combined graphs
COMBINE_COLORS = ["#06b6d4", "#f59e0b", "#10b981", "#ef4444", "#8b5cf6", "#ec4899"]

# Cached plot-area margins (fractions 0-1) keyed by graph_ids string.
# Written by GraphImageProvider.requestPixmap, read by GraphWidgetProvider.getPlotMargins.
_plot_margins: dict[str, dict[str, float]] = {}

# Graph types
GRAPH_TYPES = [
    "line",         # default: solid line
    "scatter",      # dots only
    "line_dots",    # line + dot markers
    "bar",          # vertical bars
    "area",         # filled area under curve
    "step",         # step plot
    "moving_avg",   # line + moving average overlay
    "trend",        # line + polynomial trend overlay
]


def _plot_data(pw, x, y, color, name, graph_type, bg_color, draw_mode: str = "auto"):
    """Plot data on *pw* using the specified graph_type.

    ``draw_mode`` (used only when graph_type is "line"/"scatter"/"line_dots" or
    passed explicitly) overrides the base rendering:
      - "auto"    → respect graph_type
      - "line"    → solid line, no markers
      - "points"  → markers only, no line
      - "both"    → line with markers
    Other graph_types (bar, area, step, trend…) ignore draw_mode.
    """
    xa = np.array(x, dtype=float)
    ya = np.array(y, dtype=float)
    pen = pg.mkPen(color=color, width=2)

    # Apply draw_mode override for compatible graph types
    if draw_mode in ("line", "points", "both") and graph_type in (
        "line", "scatter", "line_dots"
    ):
        graph_type = {"line": "line", "points": "scatter", "both": "line_dots"}[draw_mode]

    if graph_type == "scatter":
        pw.plot(xa, ya, pen=None,
                symbol='o', symbolSize=6,
                symbolBrush=pg.mkBrush(color),
                symbolPen=pg.mkPen(color, width=1),
                name=name)
    elif graph_type == "line_dots":
        pw.plot(xa, ya, pen=pen,
                symbol='o', symbolSize=5,
                symbolBrush=pg.mkBrush(color),
                symbolPen=pg.mkPen(color, width=1),
                name=name, connect='finite')
    elif graph_type == "bar":
        bar = pg.BarGraphItem(x=xa, height=ya, width=(xa[1]-xa[0])*0.7 if len(xa) > 1 else 0.7,
                              brush=pg.mkBrush(color + "80"),
                              pen=pg.mkPen(color, width=1))
        pw.addItem(bar)
        # Also add an invisible scatter for legend
        if name:
            pw.plot([], [], pen=pg.mkPen(color, width=2), name=name)
    elif graph_type == "area":
        curve = pw.plot(xa, ya, pen=pen, name=name)
        curve.setFillLevel(0)
        curve.setBrush(pg.mkBrush(color + "40"))
    elif graph_type == "step":
        pw.plot(xa, ya, pen=pen, stepMode='left', name=name)
    elif graph_type == "moving_avg":
        pw.plot(xa, ya, pen=pg.mkPen(color=color, width=1, style=Qt.DashLine), name=name)
        window = max(5, len(ya) // 20)
        kernel = np.ones(window) / window
        if len(ya) >= window:
            avg = np.convolve(ya, kernel, mode='valid')
            avg_x = xa[window-1:]
            avg_name = (name + " MA") if name else "MA"
            pw.plot(avg_x, avg, pen=pg.mkPen(color=color, width=3), name=avg_name)
    elif graph_type == "trend":
        pw.plot(xa, ya, pen=pg.mkPen(color=color, width=1, style=Qt.DashLine), name=name)
        deg = min(3, max(1, len(xa) // 30))
        coeffs = np.polyfit(xa, ya, deg)
        trend_y = np.polyval(coeffs, xa)
        trend_name = (name + " Trend") if name else "Trend"
        pw.plot(xa, trend_y, pen=pg.mkPen(color=color, width=3), name=trend_name)
    elif graph_type == "trend_linear":
        pw.plot(xa, ya, pen=pg.mkPen(color=color, width=1, style=Qt.DashLine), name=name)
        coeffs = np.polyfit(xa, ya, 1)
        trend_y = np.polyval(coeffs, xa)
        slope = coeffs[0]
        trend_name = (name + " Lineal") if name else "Lineal"
        pw.plot(xa, trend_y, pen=pg.mkPen(color=color, width=3), name=trend_name)
    else:  # "line" (default)
        pw.plot(xa, ya, pen=pen, name=name, connect='finite')


class _TimestampAxisItem(pg.AxisItem):
    """Custom axis that shows DDD:HH:MM:SS timestamps instead of seconds offset."""

    def __init__(self, t0: float, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self._t0 = t0

    def tickStrings(self, values, scale, spacing):
        result = []
        for v in values:
            total = self._t0 + v
            days = int(total // 86400)
            rem = total % 86400
            hh = int(rem // 3600)
            rem %= 3600
            mm = int(rem // 60)
            ss = rem % 60
            s_int = int(ss)
            frac = int((ss - s_int) * 1000)
            if days > 0:
                result.append(f"{days}d {hh:02d}:{mm:02d}:{s_int:02d}.{frac:03d}")
            else:
                result.append(f"{hh:02d}:{mm:02d}:{s_int:02d}.{frac:03d}")
        return result


def _render_plot(graph_manager, graph_ids, bg_color, grid_color,
                 line_color, text_color, title, w=800, h=500,
                 show_grid=True, graph_type="line",
                 xmin=None, xmax=None, ymin=None, ymax=None,
                 x_label="", y_label="", x_axis_mode=0):
    """Render one or more graph_ids into a single PlotWidget → QPixmap.
    Supports zoom via xmin/xmax/ymin/ymax and multiple graph_types."""
    pg.setConfigOptions(antialias=True)

    # Use custom timestamp axis when mode=1
    if x_axis_mode == 1:
        t0 = 0.0
        if len(graph_ids) == 1:
            t0 = graph_manager.getGraphT0(graph_ids[0])
        ts_axis = _TimestampAxisItem(t0, orientation="bottom")
        pw = pg.PlotWidget(axisItems={"bottom": ts_axis})
    else:
        pw = pg.PlotWidget()
    pw.setBackground(bg_color)

    # Add padding so axis labels aren't clipped
    pw.plotItem.setContentsMargins(20, 18, 32, 22)

    pw.getAxis("bottom").setPen(pg.mkPen(color=text_color))
    pw.getAxis("left").setPen(pg.mkPen(color=text_color))
    pw.getAxis("bottom").setHeight(42)
    pw.getAxis("left").setWidth(60)
    pw.getAxis("bottom").setStyle(tickLength=-6, tickTextOffset=6)
    pw.getAxis("left").setStyle(tickLength=-6, tickTextOffset=6)
    pw.getAxis("bottom").setTextPen(pg.mkPen(color=text_color))
    pw.getAxis("left").setTextPen(pg.mkPen(color=text_color))

    label_style = {"color": text_color, "font-size": "11pt", "font-family": "Segoe UI, Arial, sans-serif"}
    if x_label:
        pw.setLabel("bottom", x_label, **label_style)
    if y_label:
        pw.setLabel("left", y_label, **label_style)
    if show_grid:
        pw.showGrid(x=True, y=True, alpha=0.3)

    if isinstance(graph_ids, str):
        graph_ids = [graph_ids]

    multi = len(graph_ids) > 1
    # Check if any single graph has multiple series
    needs_legend = multi
    if not multi and len(graph_ids) == 1:
        peek = graph_manager.loadGraphData(graph_ids[0])
        if len(peek.get("series", [])) > 1:
            needs_legend = True
    if needs_legend:
        pw.addLegend(offset=(10, 10))

    has_data = False
    color_idx = 0
    for i, gid in enumerate(graph_ids):
        data = graph_manager.loadGraphData(gid)
        x = data.get("x", [])
        series = data.get("series", [])

        # Multi-series within a single graph (multi-column selection)
        if series and len(series) > 1:
            for s in series:
                sy = s.get("y", [])
                sname = s.get("name", "")
                sunit = s.get("unit", "")
                label = f"{sname} ({sunit})" if sunit else sname
                color = COMBINE_COLORS[color_idx % len(COMBINE_COLORS)]
                color_idx += 1
                if x and sy:
                    _plot_data(pw, x, sy, color, label, graph_type, bg_color)
                    has_data = True
        else:
            y = data.get("y", [])
            color = COMBINE_COLORS[i % len(COMBINE_COLORS)] if multi else line_color
            color_idx += 1
            if x and y:
                meta = graph_manager.getGraphMeta(gid)
                name = meta.get("name", gid) if multi else None
                _plot_data(pw, x, y, color, name, graph_type, bg_color)
                has_data = True

    if not has_data:
        sample_x = np.linspace(0, 10, 100)
        sample_y = np.sin(sample_x)
        pw.plot(sample_x, sample_y, pen=pg.mkPen(color=line_color, width=2, style=Qt.DashLine))

    # Apply zoom ranges
    if xmin is not None and xmax is not None:
        pw.setXRange(xmin, xmax, padding=0)
    if ymin is not None and ymax is not None:
        pw.setYRange(ymin, ymax, padding=0)

    pw.resize(w, h)

    exporter = ImageExporter(pw.plotItem)
    exporter.parameters()["width"] = w
    img: QImage = exporter.export(toBytes=True)

    # ── Extract actual plot-area margins (fractions of image) ──
    # After export, the scene layout is finalised so geometry is accurate
    pi_rect = pw.plotItem.sceneBoundingRect()
    vb_rect = pw.plotItem.getViewBox().sceneBoundingRect()
    if pi_rect.width() > 0 and pi_rect.height() > 0:
        margins = {
            "left":   (vb_rect.left()   - pi_rect.left()) / pi_rect.width(),
            "right":  (vb_rect.right()  - pi_rect.left()) / pi_rect.width(),
            "top":    (vb_rect.top()    - pi_rect.top())  / pi_rect.height(),
            "bottom": (vb_rect.bottom() - pi_rect.top())  / pi_rect.height(),
        }
    else:
        margins = {"left": 0.10, "right": 0.95, "top": 0.08, "bottom": 0.88}

    return QPixmap.fromImage(img), pw, margins


class GraphImageProvider(QQuickImageProvider):
    """
    QML image provider for rendered graphs.
    URL format:
      image://graphs/{ids}/{bg}/{grid}/{line}/{text}/{title}/{type}/{zoom}/{xlabel}/{ylabel}/{cachebust}
      - ids: \"id1\" or \"id1+id2+id3\"
      - colors WITHOUT '#' prefix
      - type: line|scatter|line_dots|bar|area|step|moving_avg|trend
      - zoom: \"none\" or \"xmin,xmax,ymin,ymax\"
      - xlabel/ylabel: \"nolabel\" or unit text (spaces replaced with _)
    """

    def __init__(self, graph_manager: GraphManager):
        super().__init__(QQuickImageProvider.Pixmap)
        self._graph_manager = graph_manager

    def requestPixmap(self, id_str: str, size: QSize, requestedSize: QSize):
        parts = id_str.split("/")
        graph_ids_str = parts[0] if len(parts) > 0 else ""
        bg_color   = "#" + parts[1] if len(parts) > 1 else "#0f172a"
        grid_color = "#" + parts[2] if len(parts) > 2 else "#1e293b"
        line_color = "#" + parts[3] if len(parts) > 3 else "#06b6d4"
        text_color = "#" + parts[4] if len(parts) > 4 else "#e2e8f0"
        title      = parts[5] if len(parts) > 5 else ""
        graph_type = parts[6] if len(parts) > 6 else "line"
        zoom_str   = parts[7] if len(parts) > 7 else "none"
        x_label    = parts[8].replace("_", " ") if len(parts) > 8 and parts[8] != "nolabel" else ""
        y_label    = parts[9].replace("_", " ") if len(parts) > 9 and parts[9] != "nolabel" else ""
        x_axis_mode = int(parts[10]) if len(parts) > 10 and parts[10].isdigit() else 0

        title = title.replace("_", " ")
        graph_ids = graph_ids_str.split("+") if "+" in graph_ids_str else [graph_ids_str]

        if graph_type not in GRAPH_TYPES:
            graph_type = "line"

        xmin = xmax = ymin = ymax = None
        if zoom_str != "none":
            try:
                zparts = zoom_str.split(",")
                xmin, xmax, ymin, ymax = float(zparts[0]), float(zparts[1]), float(zparts[2]), float(zparts[3])
            except (ValueError, IndexError):
                pass

        w = 800
        h = 500
        if requestedSize.isValid() and requestedSize.width() > 0:
            w = requestedSize.width()
            h = max(300, int(w * 0.625))

        try:
            pixmap, _, margins = _render_plot(
                self._graph_manager, graph_ids,
                bg_color, grid_color, line_color, text_color, title, w, h,
                graph_type=graph_type,
                xmin=xmin, xmax=xmax, ymin=ymin, ymax=ymax,
                x_label=x_label, y_label=y_label,
                x_axis_mode=x_axis_mode
            )
            _plot_margins[graph_ids_str] = margins
            return pixmap
        except Exception as e:
            print(f"[GraphProvider] RENDER ERROR: {e}")
            return QPixmap(w, h)


class GraphWidgetProvider(QObject):
    """QObject exposing graph utility slots to QML."""

    def __init__(self, graph_manager: GraphManager, parent=None):
        super().__init__(parent)
        self._graph_manager = graph_manager

    # ── Plot-area margins (computed during last render) ──
    @Slot(str, result=str)
    def getPlotMargins(self, graph_ids_str: str) -> str:
        """Return JSON {left, right, top, bottom} fractions of image."""
        m = _plot_margins.get(graph_ids_str)
        if m:
            return json.dumps(m)
        return json.dumps({"left": 0.10, "right": 0.95, "top": 0.08, "bottom": 0.88})

    # ── Data range (for zoom reset) ──
    @Slot(str, result=str)
    def getDataRange(self, graph_id: str) -> str:
        """Return JSON: {xmin, xmax, ymin, ymax} of the full data."""
        data = self._graph_manager.loadGraphData(graph_id)
        x = data.get("x", [])
        y = data.get("y", [])
        series = data.get("series", [])
        if not x or (not y and not series):
            return ""
        xa = np.array(x)
        # Combine y ranges from all series
        if series and len(series) > 1:
            all_y = []
            for s in series:
                all_y.extend(s.get("y", []))
            ya = np.array(all_y)
        else:
            ya = np.array(y)
        return json.dumps({
            "xmin": float(xa.min()), "xmax": float(xa.max()),
            "ymin": float(ya.min()), "ymax": float(ya.max())
        })

    # ── Nearest point for tooltip ──
    @Slot(str, float, float, float, float, float, float, result=str)
    def getNearestPoint(self, graph_id: str,
                        norm_x: float, norm_y: float,
                        xmin: float, xmax: float,
                        ymin: float, ymax: float) -> str:
        """Given normalised mouse coords (0-1) and current axis ranges,
        return JSON {x, y, px, py} where px/py are normalized positions
        of the nearest data point (for positioning the tooltip)."""
        data = self._graph_manager.loadGraphData(graph_id)
        x = data.get("x", [])
        y = data.get("y", [])
        if not x or not y:
            return ""
        xa, ya = np.array(x, dtype=float), np.array(y, dtype=float)

        # Map normalized mouse pos to data coords
        data_x = xmin + norm_x * (xmax - xmin)
        data_y = ymin + (1.0 - norm_y) * (ymax - ymin)  # y is inverted in screen

        # Find nearest point (use normalized distance)
        x_range = xmax - xmin if xmax != xmin else 1
        y_range = ymax - ymin if ymax != ymin else 1
        dist = ((xa - data_x) / x_range) ** 2 + ((ya - data_y) / y_range) ** 2
        idx = int(np.argmin(dist))

        # Normalized position of the nearest point for tooltip placement
        px = (xa[idx] - xmin) / x_range if x_range else 0.5
        py = 1.0 - (ya[idx] - ymin) / y_range if y_range else 0.5

        return json.dumps({
            "x": round(float(xa[idx]), 4),
            "y": round(float(ya[idx]), 4),
            "px": round(float(px), 4),
            "py": round(float(py), 4)
        })

    # ── Y value at a given X (for markers) ──
    @Slot(str, float, result=str)
    def getYAtX(self, graph_id: str, data_x: float) -> str:
        """Return JSON {x, y} of the nearest point to data_x."""
        data = self._graph_manager.loadGraphData(graph_id)
        x = data.get("x", [])
        y = data.get("y", [])
        if not x or not y:
            return ""
        xa = np.array(x, dtype=float)
        ya = np.array(y, dtype=float)
        idx = int(np.argmin(np.abs(xa - data_x)))
        return json.dumps({"x": round(float(xa[idx]), 4), "y": round(float(ya[idx]), 4)})

    @Slot(str, result=str)
    def getGraphError(self, graph_id: str) -> str:
        data = self._graph_manager.loadGraphData(graph_id)
        return data.get("error", "")

    @Slot(str, result=str)
    def getGraphStats(self, graph_id: str) -> str:
        """Return data analysis as a formatted string."""
        data = self._graph_manager.loadGraphData(graph_id)
        x = data.get("x", [])
        y = data.get("y", [])
        series = data.get("series", [])
        if not y and not series:
            return "No data"

        def _count_cycles(ya):
            """Count complete cycles by detecting mean-crossings."""
            if len(ya) < 3:
                return 0
            mean = ya.mean()
            shifted = ya - mean
            crossings = int(np.sum(np.diff(np.sign(shifted)) != 0))
            return max(0, crossings // 2)

        # Multi-series stats
        if series and len(series) > 1:
            lines = [f"Puntos: {len(x)}",
                     f"Rango X: [{min(x):.2f}, {max(x):.2f}]", ""]
            for s in series:
                sy = np.array(s.get("y", []))
                sname = s.get("name", "?")
                sunit = s.get("unit", "")
                label = f"{sname} ({sunit})" if sunit else sname
                cycles = _count_cycles(sy)
                lines.append(f"── {label} ──")
                lines.append(f"  Min: {sy.min():.4f}")
                lines.append(f"  Max: {sy.max():.4f}")
                lines.append(f"  Media: {sy.mean():.4f}")
                lines.append(f"  Std: {sy.std():.4f}")
                lines.append(f"  Ciclos: {cycles}")
                lines.append("")
            return "\n".join(lines)

        ya = np.array(y)
        cycles = _count_cycles(ya)
        return (
            f"Puntos: {len(y)}\n"
            f"Min: {ya.min():.4f}\n"
            f"Max: {ya.max():.4f}\n"
            f"Media: {ya.mean():.4f}\n"
            f"Std: {ya.std():.4f}\n"
            f"Rango X: [{min(x):.2f}, {max(x):.2f}]\n"
            f"Ciclos: {cycles}"
        )

    @Slot(str, str, str, str, str, str, str, result=str)
    def exportGraphPng(self, graph_id: str, save_path: str,
                       bg_color: str, grid_color: str, line_color: str,
                       text_color: str, title: str) -> str:
        """Export graph as PNG. Returns '' on success or error message."""
        try:
            pixmap, _, _m = _render_plot(
                self._graph_manager, graph_id,
                bg_color, grid_color, line_color, text_color, title
            )
            pixmap.save(save_path, "PNG")
            return ""
        except Exception as e:
            return str(e)

    @Slot(str, str, result=str)
    def exportGraphCsv(self, graph_id: str, save_path: str) -> str:
        """Export graph data as CSV. Returns '' on success or error message."""
        try:
            data = self._graph_manager.loadGraphData(graph_id)
            x = data.get("x", [])
            y = data.get("y", [])
            series = data.get("series", [])
            meta = self._graph_manager.getGraphMeta(graph_id)
            with open(save_path, "w", encoding="utf-8") as f:
                f.write(f"# {meta.get('name', graph_id)}\n")
                if series and len(series) > 1:
                    headers = ["x"] + [s.get("name", f"y{i}") for i, s in enumerate(series)]
                    f.write("# " + ", ".join(headers) + "\n")
                    for ri in range(len(x)):
                        row = [str(x[ri])] + [str(s["y"][ri]) if ri < len(s["y"]) else "" for s in series]
                        f.write(", ".join(row) + "\n")
                else:
                    f.write("# x, y\n")
                    for xi, yi in zip(x, y):
                        f.write(f"{xi}, {yi}\n")
            return ""
        except Exception as e:
            return str(e)

    @Slot(str, str, str, str, str, str)
    def copyGraphToClipboard(self, graph_id: str, bg_color: str,
                             grid_color: str, line_color: str,
                             text_color: str, title: str):
        """Copy graph image to system clipboard."""
        try:
            pixmap, _, _m = _render_plot(
                self._graph_manager, graph_id,
                bg_color, grid_color, line_color, text_color, title
            )
            QGuiApplication.clipboard().setPixmap(pixmap)
        except Exception as e:
            print(f"Clipboard error: {e}")

    @Slot(str, str, result=str)
    def exportAllDecodedCsv(self, graph_id: str, save_path: str) -> str:
        """Export ALL decoded 1553 parameters to a single CSV.
        Returns '' on success or error message."""
        try:
            gm = self._graph_manager
            meta = gm._meta.get(graph_id, {})
            log_file = meta.get("log_file", "")
            if not log_file or not os.path.exists(log_file):
                return "Log file not found"

            # Get all available decoded columns
            raw_cols = gm._get_1553_columns(log_file)
            if not raw_cols:
                return "No decoded columns found"

            all_indices = [c["index"] for c in raw_cols]
            col_names = [c["name"] for c in raw_cols]
            col_units = [c.get("unit", "") for c in raw_cols]

            # Load data for ALL columns in a single pass
            data = gm._load_1553_data(log_file, all_indices)
            x = data.get("x", [])
            series = data.get("series", [])
            y = data.get("y", [])

            if not x:
                return "No data"

            with open(save_path, "w", encoding="utf-8") as f:
                # Header row: names
                headers = ["Time (s)"] + [
                    f"{n} ({u})" if u else n
                    for n, u in zip(col_names, col_units)
                ]
                f.write(",".join(headers) + "\n")

                # Data rows
                if series and len(series) > 1:
                    for ri in range(len(x)):
                        row = [str(x[ri])]
                        for s in series:
                            sy = s.get("y", [])
                            row.append(str(sy[ri]) if ri < len(sy) else "")
                        f.write(",".join(row) + "\n")
                elif y:
                    for xi, yi in zip(x, y):
                        f.write(f"{xi},{yi}\n")

            return ""
        except Exception as e:
            return str(e)

    @Slot(str, result=str)
    def getAllDecodedStats(self, graph_id: str) -> str:
        """Compute stats for ALL decoded 1553 parameters.
        Returns JSON array of {name, unit, min, max, mean, std, count}."""
        try:
            gm = self._graph_manager
            meta = gm._meta.get(graph_id, {})
            log_file = meta.get("log_file", "")
            if not log_file or not os.path.exists(log_file):
                return "[]"

            raw_cols = gm._get_1553_columns(log_file)
            if not raw_cols:
                return "[]"

            all_indices = [c["index"] for c in raw_cols]
            data = gm._load_1553_data(log_file, all_indices)
            x = data.get("x", [])
            series = data.get("series", [])
            y = data.get("y", [])

            if not x:
                return "[]"

            results = []
            if series and len(series) > 1:
                for ci, s in enumerate(series):
                    sy = np.array(s.get("y", []), dtype=float)
                    valid = sy[~np.isnan(sy)]
                    if len(valid) == 0:
                        continue
                    col = raw_cols[ci] if ci < len(raw_cols) else {}
                    results.append({
                        "name": col.get("name", f"Col {ci}"),
                        "unit": col.get("unit", ""),
                        "min": round(float(valid.min()), 4),
                        "max": round(float(valid.max()), 4),
                        "mean": round(float(valid.mean()), 4),
                        "std": round(float(valid.std()), 4),
                        "count": int(len(valid)),
                    })
            elif y:
                ya = np.array(y, dtype=float)
                valid = ya[~np.isnan(ya)]
                if len(valid) > 0:
                    col = raw_cols[0] if raw_cols else {}
                    results.append({
                        "name": col.get("name", "Value"),
                        "unit": col.get("unit", ""),
                        "min": round(float(valid.min()), 4),
                        "max": round(float(valid.max()), 4),
                        "mean": round(float(valid.mean()), 4),
                        "std": round(float(valid.std()), 4),
                        "count": int(len(valid)),
                    })

            return json.dumps(results)
        except Exception as e:
            return "[]"


def _safe_hex_color(raw: str, default: str) -> str:
    """Normalize a color token from URL parts to a #RRGGBB-like string."""
    txt = (raw or "").strip()
    if not txt:
        return default
    if txt.startswith("#"):
        return txt
    return "#" + txt


def _render_series_plot(series_payload: dict,
                        bg_color: str, grid_color: str,
                        text_color: str, title: str,
                        w: int = 800, h: int = 500,
                        show_grid: bool = True,
                        graph_type: str = "line",
                        xmin=None, xmax=None, ymin=None, ymax=None,
                        x_label: str = "", y_label: str = "",
                        time_axis: bool = False,
                        show_legend: bool = True,
                        legend_pos: str = "tl",
                        draw_mode: str = "auto",
                        gap_threshold: float = 0.0,
                        periods: list | None = None):
    """Render generic series payload to QPixmap using pyqtgraph.

    Payload format:
      {
        "series": [
          {"name": "Cell 1", "x": [...], "y": [...]},
          ...
        ]
      }
    When ``time_axis=True`` the bottom axis is rendered as a human-readable
    date/time axis (pg.DateAxisItem) and x-values are interpreted as Unix
    timestamps (seconds since epoch).
    """
    pg.setConfigOptions(antialias=True)
    if time_axis:
        axis = pg.DateAxisItem(orientation="bottom")
        pw = pg.PlotWidget(axisItems={"bottom": axis})
    else:
        pw = pg.PlotWidget()
    pw.setBackground(bg_color)
    pw.plotItem.setContentsMargins(20, 18, 32, 22)

    pw.getAxis("bottom").setHeight(42)
    pw.getAxis("left").setWidth(60)
    pw.getAxis("bottom").setStyle(tickLength=-6, tickTextOffset=6)
    pw.getAxis("left").setStyle(tickLength=-6, tickTextOffset=6)
    pw.getAxis("bottom").setPen(pg.mkPen(color=text_color))
    pw.getAxis("left").setPen(pg.mkPen(color=text_color))
    pw.getAxis("bottom").setTextPen(pg.mkPen(color=text_color))
    pw.getAxis("left").setTextPen(pg.mkPen(color=text_color))
    if show_grid:
        pw.showGrid(x=True, y=True, alpha=0.3)

    label_style = {"color": text_color, "font-size": "11pt", "font-family": "Segoe UI, Arial, sans-serif"}
    # Intentionally do NOT render title or axis labels inside the image:
    # the surrounding QML card already shows the title and the axis meaning
    # is conveyed by the Tiempo/Ciclos toggle + yLabel in the card header.
    _ = (x_label, y_label, title, label_style)

    payload_series = series_payload.get("series", []) if isinstance(series_payload, dict) else []
    needs_legend = show_legend and len(payload_series) > 1
    if needs_legend:
        # legend_pos: "tl" | "tr" | "bl" | "br"
        pos_map = {
            "tl": ((0, 0), (10, 10)),
            "tr": ((1, 0), (-10, 10)),
            "bl": ((0, 1), (10, -10)),
            "br": ((1, 1), (-10, -10)),
        }
        parent_anchor, offset = pos_map.get(legend_pos, pos_map["tl"])
        legend = pw.addLegend(offset=offset, labelTextColor=text_color)
        try:
            legend.anchor(itemPos=parent_anchor, parentPos=parent_anchor, offset=offset)
        except Exception:
            pass
        try:
            # Transparent background (alpha 40/255 ≈ 16%)
            legend.setBrush(pg.mkBrush(0, 0, 0, 40))
            legend.setPen(pg.mkPen(color=grid_color, width=0))
        except Exception:
            pass

    has_data = False
    n_bar_series = len(payload_series) if graph_type == "bar" else 0
    for i, s in enumerate(payload_series):
        sy = s.get("y", []) if isinstance(s, dict) else []
        sx = s.get("x", []) if isinstance(s, dict) else []
        if not sy:
            continue
        if not sx or len(sx) != len(sy):
            sx = list(range(len(sy)))
        # Gap detection: split the line whenever Δx exceeds ``gap_threshold``.
        # We insert NaN in Y (and a duplicate X) so pyqtgraph (connect='finite')
        # breaks the polyline at those positions. Only applied for line-like
        # graph types; bars/area/step/trend use the raw arrays.
        if (
            gap_threshold
            and gap_threshold > 0
            and len(sx) >= 2
            and graph_type in ("line", "scatter", "line_dots")
        ):
            try:
                xa = np.asarray(sx, dtype=float)
                ya = np.asarray(sy, dtype=float)
                dx = np.diff(xa)
                gaps = np.where(dx > gap_threshold)[0]
                if gaps.size > 0:
                    new_x = []
                    new_y = []
                    last = 0
                    for g in gaps:
                        new_x.extend(xa[last:g + 1].tolist())
                        new_y.extend(ya[last:g + 1].tolist())
                        new_x.append(float("nan"))
                        new_y.append(float("nan"))
                        last = g + 1
                    new_x.extend(xa[last:].tolist())
                    new_y.extend(ya[last:].tolist())
                    sx = new_x
                    sy = new_y
            except Exception:
                pass
        color = COMBINE_COLORS[i % len(COMBINE_COLORS)]
        name = s.get("name", "") if isinstance(s, dict) else ""
        if graph_type == "bar" and n_bar_series > 1:
            xa = np.array(sx, dtype=float)
            ya = np.array(sy, dtype=float)
            group_w = 0.8
            bw = group_w / n_bar_series
            offset = -group_w / 2 + bw / 2 + i * bw
            bar = pg.BarGraphItem(
                x=xa + offset, height=ya, width=bw * 0.9,
                brush=pg.mkBrush(color + "cc"),
                pen=pg.mkPen(color, width=1),
            )
            pw.addItem(bar)
            if name:
                pw.plot([], [], pen=pg.mkPen(color, width=6), name=name)
        else:
            _plot_data(pw, sx, sy, color, name, graph_type, bg_color, draw_mode=draw_mode)
        has_data = True

    if not has_data:
        sample_x = np.linspace(0, 10, 100)
        sample_y = np.sin(sample_x)
        pw.plot(sample_x, sample_y, pen=pg.mkPen(color="#64748b", width=2, style=Qt.DashLine))

    # Optional vertical markers (e.g. recalibration events)
    if isinstance(series_payload, dict):
        markers = series_payload.get("markers", []) or []
        marker_color = series_payload.get("markerColor", "#f59e0b")
        for m in markers:
            try:
                if isinstance(m, dict):
                    mx = float(m.get("x"))
                    mc = m.get("color", marker_color)
                else:
                    mx = float(m)
                    mc = marker_color
            except (TypeError, ValueError):
                continue
            line = pg.InfiniteLine(
                pos=mx,
                angle=90,
                pen=pg.mkPen(color=mc, width=1.2, style=Qt.DashLine),
            )
            pw.addItem(line)

    # ── Franja overlays (analysis periods) ──
    # Dibuja cada franja como banda vertical semitransparente cyan para que el
    # usuario vea los intervalos seleccionados, aun cuando los puntos quedan
    # aislados por el filtro temporal.
    if periods and time_axis:
        try:
            band_pen = pg.mkPen(color=(34, 211, 238, 90), width=1)
            band_brush = pg.mkBrush(color=(34, 211, 238, 38))
            for (px0, px1) in periods:
                try:
                    a = float(px0); b = float(px1)
                    if not np.isfinite(a) or not np.isfinite(b) or b <= a:
                        continue
                except Exception:
                    continue
                lr = pg.LinearRegionItem(
                    values=(a, b),
                    orientation="vertical",
                    brush=band_brush,
                    pen=band_pen,
                    movable=False,
                )
                lr.setZValue(-50)
                pw.addItem(lr)
        except Exception:
            pass

    if xmin is not None and xmax is not None:
        pw.setXRange(xmin, xmax, padding=0)
    if ymin is not None and ymax is not None:
        pw.setYRange(ymin, ymax, padding=0)

    pw.resize(w, h)
    exporter = ImageExporter(pw.plotItem)
    exporter.parameters()["width"] = w
    img: QImage = exporter.export(toBytes=True)

    pi_rect = pw.plotItem.sceneBoundingRect()
    vb_rect = pw.plotItem.getViewBox().sceneBoundingRect()
    if pi_rect.width() > 0 and pi_rect.height() > 0:
        margins = {
            "left": (vb_rect.left() - pi_rect.left()) / pi_rect.width(),
            "right": (vb_rect.right() - pi_rect.left()) / pi_rect.width(),
            "top": (vb_rect.top() - pi_rect.top()) / pi_rect.height(),
            "bottom": (vb_rect.bottom() - pi_rect.top()) / pi_rect.height(),
        }
    else:
        margins = {"left": 0.10, "right": 0.95, "top": 0.08, "bottom": 0.88}

    return QPixmap.fromImage(img), margins


class BmsGraphImageProvider(QQuickImageProvider):
    """QML image provider for BMS pyqtgraph renders backed by in-memory series data."""

    def __init__(self, data_store: dict, margins_store: dict, periods_store: dict | None = None):
        super().__init__(QQuickImageProvider.Pixmap)
        self._data_store = data_store
        self._margins_store = margins_store
        self._periods_store = periods_store if periods_store is not None else {}

    def requestPixmap(self, id_str: str, size: QSize, requestedSize: QSize):
        parts = id_str.split("/")
        key = parts[0] if len(parts) > 0 else ""
        bg_color = _safe_hex_color(parts[1] if len(parts) > 1 else "", "#0f172a")
        grid_color = _safe_hex_color(parts[2] if len(parts) > 2 else "", "#1e293b")
        _line_color = _safe_hex_color(parts[3] if len(parts) > 3 else "", "#06b6d4")
        text_color = _safe_hex_color(parts[4] if len(parts) > 4 else "", "#e2e8f0")
        title = parts[5].replace("_", " ") if len(parts) > 5 else ""
        graph_type = parts[6] if len(parts) > 6 else "line"
        zoom_str = parts[7] if len(parts) > 7 else "none"
        x_label = parts[8].replace("_", " ") if len(parts) > 8 and parts[8] != "nolabel" else ""
        y_label = parts[9].replace("_", " ") if len(parts) > 9 and parts[9] != "nolabel" else ""
        # parts[10] is the cachebust counter; parts[11] (optional) = "time" to enable DateAxis
        time_axis = len(parts) > 11 and parts[11] == "time"
        # parts[12] (optional) = "noleg" hides the pyqtgraph legend inside the image
        show_legend = not (len(parts) > 12 and parts[12] == "noleg")
        # parts[13] (optional) = "tl"|"tr"|"bl"|"br" legend corner (default tl)
        legend_pos = parts[13] if len(parts) > 13 and parts[13] in ("tl", "tr", "bl", "br") else "tl"
        # parts[14] (optional) = "auto"|"line"|"points"|"both" draw mode
        draw_mode = parts[14] if len(parts) > 14 and parts[14] in ("auto", "line", "points", "both") else "auto"
        # parts[15] (optional) = float seconds; if > 0, break lines across gaps larger than this
        gap_threshold = 0.0
        if len(parts) > 15:
            try:
                gap_threshold = float(parts[15])
            except ValueError:
                gap_threshold = 0.0

        xmin = xmax = ymin = ymax = None
        if zoom_str != "none":
            try:
                zparts = zoom_str.split(",")
                xmin, xmax, ymin, ymax = float(zparts[0]), float(zparts[1]), float(zparts[2]), float(zparts[3])
            except (ValueError, IndexError):
                pass

        w = 800
        h = 500
        if requestedSize.isValid() and requestedSize.width() > 0:
            w = requestedSize.width()
            if requestedSize.height() > 0:
                h = requestedSize.height()
            else:
                h = max(300, int(w * 0.625))

        payload = self._data_store.get(key, {"series": []})
        periods = self._periods_store.get(key, []) if time_axis else []
        try:
            pixmap, margins = _render_series_plot(
                payload,
                bg_color=bg_color,
                grid_color=grid_color,
                text_color=text_color,
                title=title,
                w=w,
                h=h,
                graph_type=graph_type if graph_type in GRAPH_TYPES else "line",
                xmin=xmin,
                xmax=xmax,
                ymin=ymin,
                ymax=ymax,
                x_label=x_label,
                y_label=y_label,
                time_axis=time_axis,
                show_legend=show_legend,
                legend_pos=legend_pos,
                draw_mode=draw_mode,
                gap_threshold=gap_threshold,
                periods=periods,
            )
            self._margins_store[key] = margins
            return pixmap
        except Exception as e:
            print(f"[BmsGraphProvider] RENDER ERROR ({key}): {e}")
            return QPixmap(w, h)


class BmsGraphProvider(QObject):
    """QObject exposing BMS series storage + range/nearest-point helpers to QML."""

    def __init__(self, parent=None):
        super().__init__(parent)
        self._data_store: dict[str, dict] = {}
        self._margins_store: dict[str, dict] = {}
        # Per-chart franjas (analysis periods) used to draw colored background
        # bands on top of pyqtgraph plots. Each entry: list[(xmin_s, xmax_s)]
        # already converted to seconds-since-epoch (floats).
        self._periods_store: dict[str, list[tuple[float, float]]] = {}

    def createImageProvider(self) -> BmsGraphImageProvider:
        return BmsGraphImageProvider(
            self._data_store, self._margins_store, self._periods_store
        )

    @Slot(str, str)
    def setAnalysisPeriods(self, key: str, periods_json: str) -> None:
        """Store franjas (start/end as 'YYYY-MM-DD HH:MM:SS' strings) for a chart key.
        Converted to floats (seconds since epoch) for fast plotting overlay."""
        if not key:
            return
        try:
            from datetime import datetime
            raw = json.loads(periods_json) if periods_json else []
            out: list[tuple[float, float]] = []
            for p in raw or []:
                try:
                    s = datetime.strptime(p["start"], "%Y-%m-%d %H:%M:%S")
                    e = datetime.strptime(p["end"], "%Y-%m-%d %H:%M:%S")
                    out.append((s.timestamp(), e.timestamp()))
                except Exception:
                    continue
            self._periods_store[key] = out
        except Exception:
            self._periods_store[key] = []

    @Slot(str, str, result=bool)
    def setGraphData(self, key: str, payload_json: str) -> bool:
        if not key:
            return False
        try:
            data = json.loads(payload_json) if payload_json else {"series": []}
            if not isinstance(data, dict):
                data = {"series": []}
            if "series" not in data or not isinstance(data.get("series"), list):
                data["series"] = []
            self._data_store[key] = data
            return True
        except Exception:
            self._data_store[key] = {"series": []}
            return False

    @Slot(str)
    def clearGraphData(self, key: str):
        self._data_store.pop(key, None)
        self._margins_store.pop(key, None)

    @Slot(str, result=str)
    def getPlotMargins(self, key: str) -> str:
        m = self._margins_store.get(key)
        if m:
            return json.dumps(m)
        return json.dumps({"left": 0.10, "right": 0.95, "top": 0.08, "bottom": 0.88})

    @Slot(str, result=str)
    def getDataRange(self, key: str) -> str:
        payload = self._data_store.get(key, {"series": []})
        series_list = payload.get("series", [])
        if not series_list:
            return ""
        all_x = []
        all_y = []
        for s in series_list:
            sy = s.get("y", []) if isinstance(s, dict) else []
            sx = s.get("x", []) if isinstance(s, dict) else []
            if not sy:
                continue
            if not sx or len(sx) != len(sy):
                sx = list(range(len(sy)))
            for xv, yv in zip(sx, sy):
                try:
                    fx = float(xv)
                    fy = float(yv)
                except (TypeError, ValueError):
                    continue
                if np.isnan(fx) or np.isnan(fy):
                    continue
                all_x.append(fx)
                all_y.append(fy)

        if not all_x or not all_y:
            return ""
        return json.dumps({
            "xmin": float(min(all_x)), "xmax": float(max(all_x)),
            "ymin": float(min(all_y)), "ymax": float(max(all_y)),
        })

    @Slot(str, float, float, float, float, float, float, result=str)
    def getNearestPoint(self, key: str,
                        norm_x: float, norm_y: float,
                        xmin: float, xmax: float,
                        ymin: float, ymax: float) -> str:
        payload = self._data_store.get(key, {"series": []})
        series_list = payload.get("series", [])
        if not series_list:
            return ""

        data_x = xmin + norm_x * (xmax - xmin)
        data_y = ymin + (1.0 - norm_y) * (ymax - ymin)
        x_range = xmax - xmin if xmax != xmin else 1.0
        y_range = ymax - ymin if ymax != ymin else 1.0

        best = None
        best_dist = None
        for s in series_list:
            name = s.get("name", "") if isinstance(s, dict) else ""
            sy = s.get("y", []) if isinstance(s, dict) else []
            sx = s.get("x", []) if isinstance(s, dict) else []
            if not sy:
                continue
            if not sx or len(sx) != len(sy):
                sx = list(range(len(sy)))
            for xv, yv in zip(sx, sy):
                try:
                    fx = float(xv)
                    fy = float(yv)
                except (TypeError, ValueError):
                    continue
                if np.isnan(fx) or np.isnan(fy):
                    continue
                dist = ((fx - data_x) / x_range) ** 2 + ((fy - data_y) / y_range) ** 2
                if best_dist is None or dist < best_dist:
                    best_dist = dist
                    best = (fx, fy, name)

        if best is None:
            return ""

        px = (best[0] - xmin) / x_range if x_range else 0.5
        py = 1.0 - (best[1] - ymin) / y_range if y_range else 0.5
        return json.dumps({
            "x": round(float(best[0]), 4),
            "y": round(float(best[1]), 4),
            "name": best[2],
            "px": round(float(px), 4),
            "py": round(float(py), 4),
        })

    @Slot(str, str, str, str, str, str, int, int, result=str)
    def saveAsPng(self, key: str, file_path: str,
                  bg_color: str, grid_color: str,
                  text_color: str, title: str,
                  w: int = 1600, h: int = 900) -> str:
        """Render the chart at high resolution and write PNG to disk."""
        payload = self._data_store.get(key, {"series": []})
        try:
            if file_path.startswith("file:///"):
                file_path = file_path[8:]
            elif file_path.startswith("file://"):
                file_path = file_path[7:]
            pixmap, _ = _render_series_plot(
                payload,
                bg_color=_safe_hex_color(bg_color, "#0f172a"),
                grid_color=_safe_hex_color(grid_color, "#1e293b"),
                text_color=_safe_hex_color(text_color, "#e2e8f0"),
                title=title,
                w=max(400, int(w)),
                h=max(300, int(h)),
            )
            ok = pixmap.save(file_path, "PNG")
            return "" if ok else "No se pudo guardar el PNG"
        except Exception as e:
            return str(e)

    @Slot(str, str, str, str, str)
    def copyToClipboard(self, key: str,
                        bg_color: str, grid_color: str,
                        text_color: str, title: str):
        """Render and copy the chart image to the system clipboard."""
        payload = self._data_store.get(key, {"series": []})
        try:
            pixmap, _ = _render_series_plot(
                payload,
                bg_color=_safe_hex_color(bg_color, "#0f172a"),
                grid_color=_safe_hex_color(grid_color, "#1e293b"),
                text_color=_safe_hex_color(text_color, "#e2e8f0"),
                title=title,
                w=1600,
                h=900,
            )
            QGuiApplication.clipboard().setPixmap(pixmap)
        except Exception as e:
            print(f"BMS clipboard error: {e}")

    @Slot(str, str, result=str)
    def exportCsv(self, key: str, file_path: str) -> str:
        """Export the series as CSV. Returns '' on success or error message."""
        try:
            if file_path.startswith("file:///"):
                file_path = file_path[8:]
            elif file_path.startswith("file://"):
                file_path = file_path[7:]
            payload = self._data_store.get(key, {"series": []})
            series_list = payload.get("series", []) if isinstance(payload, dict) else []
            if not series_list:
                return "Sin datos"

            # Build a union of all x's (each series may have its own x).
            per_series_xy = []
            for s in series_list:
                sy = s.get("y", []) if isinstance(s, dict) else []
                sx = s.get("x", []) if isinstance(s, dict) else []
                if not sy:
                    continue
                if not sx or len(sx) != len(sy):
                    sx = list(range(len(sy)))
                name = s.get("name", "") or "serie"
                per_series_xy.append((name, sx, sy))

            if not per_series_xy:
                return "Sin datos"

            # Simple format: one section per series
            with open(file_path, "w", encoding="utf-8") as f:
                for name, sx, sy in per_series_xy:
                    f.write(f"# {name}\n")
                    f.write("x,y\n")
                    for xv, yv in zip(sx, sy):
                        f.write(f"{xv},{yv}\n")
                    f.write("\n")
            return ""
        except Exception as e:
            return str(e)

    @Slot(str, result=str)
    def getSeriesStats(self, key: str) -> str:
        """Return a human-readable statistics summary for the series."""
        return self.getSeriesStatsRange(key, float("nan"), float("nan"))

    @Slot(str, float, float, result=str)
    def getSeriesStatsRange(self, key: str, x_min: float, x_max: float) -> str:
        """Stats restricted to an X range (inclusive). NaN bounds = no filter."""
        payload = self._data_store.get(key, {"series": []})
        series_list = payload.get("series", []) if isinstance(payload, dict) else []
        if not series_list:
            return "Sin datos"
        use_range = not (np.isnan(x_min) or np.isnan(x_max))
        if use_range and x_min > x_max:
            x_min, x_max = x_max, x_min
        lines = []
        if use_range:
            lines.append(f"Zona de interés: X ∈ [{x_min:.3f} , {x_max:.3f}]")
            lines.append("")
        for s in series_list:
            sy = s.get("y", []) if isinstance(s, dict) else []
            sx = s.get("x", []) if isinstance(s, dict) else []
            if not sy:
                continue
            if use_range and len(sx) == len(sy):
                arr = np.array(
                    [float(sy[i]) for i in range(len(sy))
                     if isinstance(sy[i], (int, float))
                     and not np.isnan(float(sy[i]))
                     and isinstance(sx[i], (int, float))
                     and x_min <= float(sx[i]) <= x_max],
                    dtype=float,
                )
            else:
                arr = np.array(
                    [v for v in sy if isinstance(v, (int, float)) and not np.isnan(float(v))],
                    dtype=float,
                )
            if arr.size == 0:
                continue
            name = s.get("name", "") or "serie"
            lines.append(f"── {name} ──")
            lines.append(f"  Min:    {arr.min():.4f}")
            lines.append(f"  Max:    {arr.max():.4f}")
            lines.append(f"  Media:  {arr.mean():.4f}")
            lines.append(f"  Std:    {arr.std():.4f}")
            lines.append("")
        return "\n".join(lines).rstrip() or "Sin datos"

