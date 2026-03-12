# -*- coding: utf-8 -*-
"""
Graph Manager - Handles graph creation, persistence, and log file parsing.
Graphs are stored in settings.json and survive app restarts.
"""

import os
import json
import re
import uuid
from datetime import datetime
from PySide6.QtCore import QObject, Signal, Slot, Property
from src.managers.settings_manager import SettingsManager


class GraphManager(QObject):
    graphsChanged = Signal()
    graphDataReady = Signal(str, list, list)  # graph_id, x_data, y_data
    graphError = Signal(str, str)  # graph_id, error_message

    def __init__(self, settings: SettingsManager, logs_dir: str, parent=None):
        super().__init__(parent)
        self._settings = settings
        self._logs_dir = logs_dir
        os.makedirs(logs_dir, exist_ok=True)

        # Graph metadata: {graph_id: {name, log_file, created_at}}
        self._graph_meta_file = os.path.join(
            os.path.dirname(self._settings._settings_file), "graphs_meta.json"
        )
        self._meta = self._load_meta()
        self._settings.graphsChanged.connect(self.graphsChanged.emit)

    def _load_meta(self) -> dict:
        if os.path.exists(self._graph_meta_file):
            try:
                with open(self._graph_meta_file, "r", encoding="utf-8") as f:
                    return json.load(f)
            except Exception:
                pass
        return {}

    def _save_meta(self):
        with open(self._graph_meta_file, "w", encoding="utf-8") as f:
            json.dump(self._meta, f, indent=4, ensure_ascii=False)

    @Slot(str, str, result=str)
    def addGraph(self, name: str, log_file: str) -> str:
        """Add a new graph. Returns the graph ID."""
        graph_id = str(uuid.uuid4())[:8]
        self._meta[graph_id] = {
            "name": name,
            "log_file": log_file,
            "created_at": datetime.now().isoformat(),
        }
        self._save_meta()
        self._settings.addGraph(graph_id)
        return graph_id

    @Slot(str, str, int, result=str)
    def addGraphWithColumn(self, name: str, log_file: str, column: int) -> str:
        """Add a graph from a multi-column CSV with a specific column index."""
        graph_id = str(uuid.uuid4())[:8]
        self._meta[graph_id] = {
            "name": name,
            "log_file": log_file,
            "column": column,
            "created_at": datetime.now().isoformat(),
        }
        self._save_meta()
        self._settings.addGraph(graph_id)
        return graph_id

    @Slot(str, str)
    def renameGraph(self, graph_id: str, new_name: str):
        """Rename an existing graph."""
        if graph_id in self._meta:
            self._meta[graph_id]["name"] = new_name
            self._save_meta()
            self.graphsChanged.emit()

    @Slot(str)
    def removeGraph(self, graph_id: str):
        if graph_id in self._meta:
            del self._meta[graph_id]
            self._save_meta()
        self._settings.removeGraph(graph_id)

    @Slot(result="QVariantList")
    def getGraphList(self):
        """Return list of {id, name, log_file} for all graphs."""
        result = []
        for gid in self._settings.getGraphs():
            meta = self._meta.get(gid, {})
            result.append({
                "id": gid,
                "name": meta.get("name", gid),
                "log_file": meta.get("log_file", ""),
                "created_at": meta.get("created_at", ""),
            })
        return result

    @Slot(str, result="QVariantMap")
    def getGraphMeta(self, graph_id: str):
        meta = self._meta.get(graph_id, {})
        return {
            "id": graph_id,
            "name": meta.get("name", graph_id),
            "log_file": meta.get("log_file", ""),
            "created_at": meta.get("created_at", ""),
        }

    @Slot(str, result="QVariantMap")
    def loadGraphData(self, graph_id: str):
        """
        Parse the log file for a graph. Returns {x: [...], y: [...]}.
        Supports:
          - Simple CSV: x_value,y_value per line (# comments)
          - Multi-column instrument CSV: tab-separated with timestamp column
        """
        meta = self._meta.get(graph_id)
        if not meta:
            return {"x": [], "y": [], "error": "Graph not found"}

        log_file = meta.get("log_file", "")
        if not log_file or not os.path.exists(log_file):
            return {"x": [], "y": [], "error": f"Log file not found: {log_file}"}

        column = meta.get("column", -1)

        # Multi-column mode: column >= 0
        if column >= 0:
            return self._load_multicol_data(log_file, column)

        # Simple two-column mode
        x_data = []
        y_data = []
        try:
            with open(log_file, "r", encoding="utf-8") as f:
                for line_num, line in enumerate(f, 1):
                    line = line.strip()
                    if not line or line.startswith("#"):
                        continue
                    parts = line.split(",")
                    if len(parts) >= 2:
                        try:
                            x_data.append(float(parts[0].strip()))
                            y_data.append(float(parts[1].strip()))
                        except ValueError:
                            # Try tab/semicolon separated
                            for sep in ["\t", ";"]:
                                parts2 = line.split(sep)
                                if len(parts2) >= 2:
                                    try:
                                        x_data.append(float(parts2[0].strip()))
                                        y_data.append(float(parts2[1].strip()))
                                        break
                                    except ValueError:
                                        continue
            return {"x": x_data, "y": y_data, "error": ""}
        except Exception as e:
            return {"x": [], "y": [], "error": str(e)}

    def _find_header_row(self, filepath: str):
        """Find the header row in an instrument CSV.
        Returns (header_line_index, headers_list) or (None, None)."""
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                for i, line in enumerate(f):
                    line = line.strip()
                    if not line:
                        continue
                    cols = line.split("\t")
                    # Header row heuristic: has 'Time' or 'Scan' as one of the first columns
                    lower_cols = [c.strip().lower() for c in cols[:3]]
                    if len(cols) >= 3 and ("time" in lower_cols or "timestamp" in lower_cols):
                        return i, [c.strip() for c in cols]
        except Exception:
            pass
        return None, None

    def _parse_timestamp(self, ts_str: str) -> float:
        """Parse instrument timestamp to seconds from epoch.
        Handles formats like '7/14/2025 09:43:10:178'."""
        ts_str = ts_str.strip()
        # Handle milliseconds separated by last colon
        # Convert '7/14/2025 09:43:10:178' → '7/14/2025 09:43:10.178'
        parts = ts_str.rsplit(":", 1)
        if len(parts) == 2 and len(parts[1]) == 3 and parts[1].isdigit():
            ts_str = parts[0] + "." + parts[1]

        for fmt in [
            "%m/%d/%Y %H:%M:%S.%f",
            "%m/%d/%Y %H:%M:%S",
            "%Y-%m-%d %H:%M:%S.%f",
            "%Y-%m-%d %H:%M:%S",
            "%d/%m/%Y %H:%M:%S.%f",
            "%d/%m/%Y %H:%M:%S",
        ]:
            try:
                dt = datetime.strptime(ts_str, fmt)
                return dt.timestamp()
            except ValueError:
                continue
        return float("nan")

    def _load_multicol_data(self, filepath: str, column: int):
        """Load data from a multi-column instrument CSV.
        X = timestamp (seconds from first sample), Y = values in the given column."""
        header_idx, headers = self._find_header_row(filepath)
        if header_idx is None:
            return {"x": [], "y": [], "error": "Could not find header row"}

        # Find the Time column index
        time_col = -1
        for ci, h in enumerate(headers):
            if h.lower() in ("time", "timestamp"):
                time_col = ci
                break
        if time_col < 0:
            return {"x": [], "y": [], "error": "No Time column found"}

        x_data = []
        y_data = []
        t0 = None
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                for i, line in enumerate(f):
                    if i <= header_idx:
                        continue
                    line = line.strip()
                    if not line:
                        continue
                    cols = line.split("\t")
                    if len(cols) <= max(time_col, column):
                        continue
                    try:
                        ts = self._parse_timestamp(cols[time_col])
                        val = float(cols[column].strip())
                    except (ValueError, IndexError):
                        continue
                    if t0 is None:
                        t0 = ts
                    x_data.append(ts - t0)
                    y_data.append(val)
            return {"x": x_data, "y": y_data, "error": ""}
        except Exception as e:
            return {"x": [], "y": [], "error": str(e)}

    @Slot(str, result="QVariantList")
    def getLogColumns(self, filepath: str):
        """Detect if a log file is a multi-column instrument CSV.
        Returns a list of {index, name, unit} for plottable data columns,
        or an empty list if it's a simple 2-column CSV."""
        header_idx, headers = self._find_header_row(filepath)
        if header_idx is None or len(headers) < 3:
            return []

        columns = []
        for ci, h in enumerate(headers):
            hl = h.lower()
            # Skip non-data columns
            if hl in ("scan", "time", "timestamp", "") or hl.startswith("alarm"):
                continue
            # Extract name and unit from patterns like '1003 <Plate Temp> (C)'
            m = re.match(r'.*<(.+?)>\s*\((.+?)\)', h)
            if m:
                name = m.group(1).strip()
                unit = m.group(2).strip()
            else:
                name = h
                unit = ""
            columns.append({"index": ci, "name": name, "unit": unit})
        return columns

    @Slot(str, result="QVariantMap")
    def getGraphUnits(self, graph_id: str):
        """Parse units from the log file header.
        For multi-column CSVs, extracts from column header like '1003 <Plate Temp> (C)'.
        For simple CSVs, looks for patterns like: # Formato: tiempo(ms), corriente(A).
        Returns {x_unit: '...', y_unit: '...'}."""
        meta = self._meta.get(graph_id)
        if not meta:
            return {"x_unit": "", "y_unit": ""}
        log_file = meta.get("log_file", "")
        if not log_file or not os.path.exists(log_file):
            return {"x_unit": "", "y_unit": ""}

        column = meta.get("column", -1)

        # Multi-column mode: extract unit from the column header
        if column >= 0:
            header_idx, headers = self._find_header_row(log_file)
            if headers and 0 <= column < len(headers):
                h = headers[column]
                m = re.match(r'.*<(.+?)>\s*\((.+?)\)', h)
                y_unit = m.group(2).strip() if m else ""
                return {"x_unit": "s", "y_unit": y_unit}
            return {"x_unit": "s", "y_unit": ""}

        # Simple two-column mode
        try:
            with open(log_file, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if not line.startswith("#"):
                        break
                    # Match patterns like: name(unit), name(unit)
                    matches = re.findall(r'(\w+)\(([^)]+)\)', line)
                    if len(matches) >= 2:
                        return {"x_unit": matches[0][1], "y_unit": matches[1][1]}
        except Exception:
            pass
        return {"x_unit": "", "y_unit": ""}

    @Slot(result=str)
    def logsDirectory(self):
        return self._logs_dir.replace("\\", "/")
