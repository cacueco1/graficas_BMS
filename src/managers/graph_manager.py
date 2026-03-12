# -*- coding: utf-8 -*-
"""
Graph Manager - Handles graph creation, persistence, and log file parsing.
Graphs are stored in settings.json and survive app restarts.
"""

import os
import json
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
        Supports CSV-like format: each line is  x_value,y_value
        Lines starting with # are comments.
        """
        meta = self._meta.get(graph_id)
        if not meta:
            return {"x": [], "y": [], "error": "Graph not found"}

        log_file = meta.get("log_file", "")
        if not log_file or not os.path.exists(log_file):
            return {"x": [], "y": [], "error": f"Log file not found: {log_file}"}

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

    @Slot(result=str)
    def logsDirectory(self):
        return self._logs_dir.replace("\\", "/")
