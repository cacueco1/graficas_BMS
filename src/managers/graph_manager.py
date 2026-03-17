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
        meta = {
            "name": name,
            "log_file": log_file,
            "created_at": datetime.now().isoformat(),
        }
        if self._is_1553_log(log_file):
            meta["format"] = "1553"
        elif self._is_com_log(log_file):
            meta["format"] = "com"
        self._meta[graph_id] = meta
        self._save_meta()
        self._settings.addGraph(graph_id)
        return graph_id

    @Slot(str, str, int, result=str)
    def addGraphWithColumn(self, name: str, log_file: str, column: int) -> str:
        """Add a graph from a multi-column CSV with a specific column index."""
        graph_id = str(uuid.uuid4())[:8]
        meta = {
            "name": name,
            "log_file": log_file,
            "column": column,
            "created_at": datetime.now().isoformat(),
        }
        if self._is_1553_log(log_file):
            meta["format"] = "1553"
        elif self._is_com_log(log_file):
            meta["format"] = "com"
        self._meta[graph_id] = meta
        self._save_meta()
        self._settings.addGraph(graph_id)
        return graph_id

    @Slot(str, str, str, result=str)
    def addGraphWithColumns(self, name: str, log_file: str, columns_json: str) -> str:
        """Add a graph from a multi-column CSV with multiple column indices.
        columns_json is a JSON array like '[2, 4, 8]'."""
        graph_id = str(uuid.uuid4())[:8]
        cols = json.loads(columns_json)
        meta = {
            "name": name,
            "log_file": log_file,
            "columns": cols,
            "created_at": datetime.now().isoformat(),
        }
        if self._is_1553_log(log_file):
            meta["format"] = "1553"
        elif self._is_com_log(log_file):
            meta["format"] = "com"
        self._meta[graph_id] = meta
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
            "format": meta.get("format", ""),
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
        columns = meta.get("columns", [])
        fmt = meta.get("format", "")

        # 1553 Bus Monitor format
        if fmt == "1553" or (not fmt and self._is_1553_log(log_file)):
            col_list = columns if columns else ([column] if column >= 0 else [0])
            return self._load_1553_data(log_file, col_list)

        # MobaXterm COM serial log format
        if fmt == "com" or (not fmt and self._is_com_log(log_file)):
            col_list = columns if columns else ([column] if column >= 0 else [0])
            return self._load_com_data(log_file, col_list)

        # Multi-column mode (multiple series)
        if columns:
            return self._load_multicol_data(log_file, columns)

        # Single column mode
        if column >= 0:
            return self._load_multicol_data(log_file, [column])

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

    @Slot(str, result=bool)
    def is1553File(self, filepath: str) -> bool:
        """Public slot for QML to check if a file is 1553 format."""
        return self._is_1553_log(filepath)

    @Slot(str, result=bool)
    def isComLog(self, filepath: str) -> bool:
        """Public slot for QML to check if a file is a MobaXterm COM log."""
        return self._is_com_log(filepath)

    # ── MobaXterm COM Serial Log Support ──

    def _is_com_log(self, filepath: str) -> bool:
        """Check if a file is a MobaXterm COM serial log."""
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                first_line = f.readline().strip()
                return first_line.startswith("=~=~=~=") and "MobaXterm log" in first_line
        except Exception:
            return False

    def _get_com_columns(self, filepath: str):
        """Scan a MobaXterm COM log to discover all graphable data series.
        Returns list of {index, name, unit} where index encodes the series type.
        Index scheme:
          0           = Battery Voltage (mV)
          100 + cid   = Temperature Cell N (°C)
          200         = Battery SOC (%)
          201         = Battery SOH C (%)
          202         = Battery SOH R (%)
          300 + cid   = Cell N SOC (%)
          400 + cid   = Cell N SOH C (%)
          500 + cid   = Cell N SOH R (%)
          600 + cid   = Cell N Q
          700 + cid   = Cell N R0 (mΩ)
          800 + cid   = Cell N R (mΩ)
          900 + cid   = Cell N C (mF)
        """
        found_voltage = False
        found_batt_soc = False
        temp_cells = set()
        soc_cells = set()
        q_cells = set()
        param_cells = set()  # R0, R, C

        try:
            with open(filepath, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if "Voltage (mV)" in line:
                        found_voltage = True
                    if re.search(r'Cell ID \[\d+-\d+\];\s*\d+;\s*Temperature \(C\)', line):
                        m = re.search(r'Cell ID \[\d+-\d+\];\s*(\d+)', line)
                        if m:
                            temp_cells.add(int(m.group(1)))
                    # Battery-level SOC line (no "Cell ID" prefix)
                    if re.match(r'(\[.*?\]\s*)?SOC \(%\)\s*;', line):
                        found_batt_soc = True
                    # Cell SOC/SOH lines: "Cell ID ; N;SOC (%) ; ..."
                    m = re.match(r'Cell ID\s*;\s*(\d+)\s*;\s*SOC', line)
                    if m:
                        soc_cells.add(int(m.group(1)))
                    # Cell Q lines: "[ts]  Cell ID; N ;Q ; value" or "Cell ID; N ;Q ; value"
                    m = re.match(r'(?:\[.*?\]\s*)?\s*Cell ID\s*;\s*(\d+)\s*;Q\s*;', line)
                    if m:
                        q_cells.add(int(m.group(1)))
                    # Cell parameters: "Cell ID; N;R0 (mOhm) ; ..."
                    m = re.match(r'Cell ID\s*;\s*(\d+)\s*;\s*R0 \(mOhm\)', line)
                    if m:
                        param_cells.add(int(m.group(1)))
        except Exception:
            pass

        columns = []
        # Battery-level
        if found_voltage:
            columns.append({"index": 0, "name": "Battery Voltage", "unit": "mV"})
        if found_batt_soc:
            columns.append({"index": 200, "name": "Battery SOC", "unit": "%"})
            columns.append({"index": 201, "name": "Battery SOH C", "unit": "%"})
            columns.append({"index": 202, "name": "Battery SOH R", "unit": "%"})
        # Per-cell temperature
        for cid in sorted(temp_cells):
            columns.append({"index": 100 + cid, "name": f"Temp Cell {cid}", "unit": "°C"})
        # Per-cell SOC/SOH
        for cid in sorted(soc_cells):
            columns.append({"index": 300 + cid, "name": f"SOC Cell {cid}", "unit": "%"})
            columns.append({"index": 400 + cid, "name": f"SOH C Cell {cid}", "unit": "%"})
            columns.append({"index": 500 + cid, "name": f"SOH R Cell {cid}", "unit": "%"})
        # Per-cell Q
        for cid in sorted(q_cells):
            columns.append({"index": 600 + cid, "name": f"Q Cell {cid}", "unit": ""})
        # Per-cell R0, R, C
        for cid in sorted(param_cells):
            columns.append({"index": 700 + cid, "name": f"R0 Cell {cid}", "unit": "mΩ"})
            columns.append({"index": 800 + cid, "name": f"R Cell {cid}", "unit": "mΩ"})
            columns.append({"index": 900 + cid, "name": f"C Cell {cid}", "unit": "mF"})
        return columns

    def _parse_com_timestamp(self, ts_str: str) -> float:
        """Parse '[2025-08-25 09:08:47]' → epoch seconds."""
        ts_str = ts_str.strip().strip("[]")
        dt = datetime.strptime(ts_str, "%Y-%m-%d %H:%M:%S")
        return dt.timestamp()

    # Column index → (name, unit) mapping helper
    _COM_COL_INFO = {
        0: ("Battery Voltage", "mV"),
        200: ("Battery SOC", "%"), 201: ("Battery SOH C", "%"), 202: ("Battery SOH R", "%"),
    }

    def _com_col_info(self, idx):
        """Return (name, unit) for a COM log column index."""
        if idx in self._COM_COL_INFO:
            return self._COM_COL_INFO[idx]
        cid = idx % 100
        band = idx // 100
        names = {1: ("Temp Cell", "°C"), 3: ("SOC Cell", "%"), 4: ("SOH C Cell", "%"),
                 5: ("SOH R Cell", "%"), 6: ("Q Cell", ""), 7: ("R0 Cell", "mΩ"),
                 8: ("R Cell", "mΩ"), 9: ("C Cell", "mF")}
        prefix, unit = names.get(band, ("Unknown", ""))
        return (f"{prefix} {cid}", unit)

    def _load_com_data(self, filepath: str, columns):
        """Load time-series data from a MobaXterm COM log.
        columns: list of encoded indices (see _get_com_columns docstring).
        Returns {x, y, series, error}."""
        if isinstance(columns, int):
            columns = [columns]

        # Classify what we need
        want = set(columns)
        want_voltage = 0 in want
        want_batt_soc = bool(want & {200, 201, 202})
        want_temp_cells = {c - 100 for c in want if 100 <= c < 200}
        want_soc_cells = {c - 300 for c in want if 300 <= c < 400}
        want_sohc_cells = {c - 400 for c in want if 400 <= c < 500}
        want_sohr_cells = {c - 500 for c in want if 500 <= c < 600}
        want_q_cells = {c - 600 for c in want if 600 <= c < 700}
        want_r0_cells = {c - 700 for c in want if 700 <= c < 800}
        want_r_cells = {c - 800 for c in want if 800 <= c < 900}
        want_c_cells = {c - 900 for c in want if 900 <= c < 1000}

        series_x = {c: [] for c in columns}
        series_y = {c: [] for c in columns}
        t0 = None
        current_ts = None

        def _append(col_key, ts, val):
            nonlocal t0
            if t0 is None:
                t0 = ts
            series_x[col_key].append(ts - t0)
            series_y[col_key].append(val)

        try:
            with open(filepath, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    # Parse standalone timestamp
                    if line.startswith("[") and line.endswith("]") and len(line) == 21:
                        try:
                            current_ts = self._parse_com_timestamp(line)
                        except (ValueError, IndexError):
                            pass
                        continue
                    # Inline timestamp at start of data line
                    ts_match = re.match(r'\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\]\s*(.*)', line)
                    if ts_match:
                        try:
                            current_ts = self._parse_com_timestamp(ts_match.group(1))
                        except (ValueError, IndexError):
                            pass
                        line = ts_match.group(2).strip()
                        if not line:
                            continue

                    if current_ts is None:
                        continue

                    # ── Battery Voltage ──
                    if want_voltage:
                        vm = re.search(r'Voltage \(mV\);\s*([\d.]+)', line)
                        if vm:
                            _append(0, current_ts, float(vm.group(1)))

                    # ── Battery-level SOC / SOH C / SOH R ──
                    if want_batt_soc and not line.startswith("Cell ID"):
                        bm = re.match(
                            r'SOC \(%\)\s*;\s*([\d.]+)\s*;'
                            r'\s*SOH C \(%\)\s*;\s*([\d.]+)\s*;'
                            r'\s*SOH R \(%\)\s*;\s*([\d.]+)',
                            line
                        )
                        if bm:
                            if 200 in want:
                                _append(200, current_ts, float(bm.group(1)))
                            if 201 in want:
                                _append(201, current_ts, float(bm.group(2)))
                            if 202 in want:
                                _append(202, current_ts, float(bm.group(3)))

                    # ── Cell Temperature ──
                    if want_temp_cells:
                        tm = re.search(
                            r'Cell ID \[\d+-\d+\];\s*(\d+);\s*Temperature \(C\);\s*(-?[\d.]+)',
                            line
                        )
                        if tm:
                            cid = int(tm.group(1))
                            if cid in want_temp_cells:
                                _append(100 + cid, current_ts, float(tm.group(2)))

                    # ── Cell SOC / SOH C / SOH R ──
                    if want_soc_cells or want_sohc_cells or want_sohr_cells:
                        cm = re.match(
                            r'Cell ID\s*;\s*(\d+)\s*;'
                            r'\s*SOC \(%\)\s*;\s*([\d.]+)\s*;'
                            r'\s*SOH C \(%\)\s*;\s*([\d.]+)\s*;'
                            r'\s*SOH R \(%\)\s*;\s*([\d.]+)',
                            line
                        )
                        if cm:
                            cid = int(cm.group(1))
                            if cid in want_soc_cells:
                                _append(300 + cid, current_ts, float(cm.group(2)))
                            if cid in want_sohc_cells:
                                _append(400 + cid, current_ts, float(cm.group(3)))
                            if cid in want_sohr_cells:
                                _append(500 + cid, current_ts, float(cm.group(4)))

                    # ── Cell Q ──
                    if want_q_cells:
                        qm = re.match(
                            r'(?:\[.*?\]\s*)?\s*Cell ID\s*;\s*(\d+)\s*;Q\s*;\s*([\d.]+)',
                            line
                        )
                        if qm:
                            cid = int(qm.group(1))
                            if cid in want_q_cells:
                                _append(600 + cid, current_ts, float(qm.group(2)))

                    # ── Cell R0, R, C ──
                    if want_r0_cells or want_r_cells or want_c_cells:
                        pm = re.match(
                            r'Cell ID\s*;\s*(\d+)\s*;'
                            r'\s*R0 \(mOhm\)\s*;\s*([\d.]+)\s*;'
                            r'\s*R \(mOhm\)\s*;\s*([\d.]+)\s*;'
                            r'\s*C \(mF\)\s*;\s*([\d.]+)',
                            line
                        )
                        if pm:
                            cid = int(pm.group(1))
                            if cid in want_r0_cells:
                                _append(700 + cid, current_ts, float(pm.group(2)))
                            if cid in want_r_cells:
                                _append(800 + cid, current_ts, float(pm.group(3)))
                            if cid in want_c_cells:
                                _append(900 + cid, current_ts, float(pm.group(4)))

            # Build series metadata
            all_series = []
            for c in columns:
                name, unit = self._com_col_info(c)
                all_series.append({"y": series_y[c], "name": name, "unit": unit})

            # Single series → straightforward
            if len(columns) == 1:
                return {
                    "x": series_x[columns[0]],
                    "y": series_y[columns[0]],
                    "series": all_series,
                    "error": ""
                }

            # Multi-series → merge onto common X axis
            all_x_set = set()
            for c in columns:
                all_x_set.update(series_x[c])
            common_x = sorted(all_x_set)

            merged_series = []
            for i, c in enumerate(columns):
                lookup = dict(zip(series_x[c], series_y[c]))
                interpolated = [lookup.get(t, float('nan')) for t in common_x]
                merged_series.append({"y": interpolated,
                                      "name": all_series[i]["name"],
                                      "unit": all_series[i]["unit"]})

            return {
                "x": common_x,
                "y": merged_series[0]["y"] if merged_series else [],
                "series": merged_series,
                "error": ""
            }
        except Exception as e:
            return {"x": [], "y": [], "series": [], "error": str(e)}

    # ── 1553 ICD Definitions (TDE BMS ICDs) ──

    # Housekeeping fields (SA=03, RT→BC, 6 data words = 96 bits)
    # Bits extracted LSB-first from concatenated 16-bit words
    # Battery error flag names (bit index → name)  from ICD "Houskeeping" sheet
    _BATT_ERROR_FLAGS = {
        0: "Sngl Cell Over-Charge",
        1: "Multi Cell Over-Charge",
        2: "Sngl Cell Over-Discharge",
        3: "Multi Cell Over-Discharge",
        4: "Sngl Cell Over-Temp",
        5: "Multi Cell Over-Temp",
        6: "Cell Temp Critical",
        7: "Battery Over-Charge",
        8: "Battery Over-Discharge",
        9: "Sngl String Over-Current",
        10: "Multi String Over-Current",
    }
    # BMS error flag names
    _BMS_ERROR_FLAGS = {
        0: "Balance System Error",
        1: "Battery Monitoring Error",
    }

    _ICD_HK_FIELDS = [
        {"name": "Battery Status",      "offset": 0,  "length": 2,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
         "enum": {0: "Nominal", 1: "Degraded", 2: "Alarm", 3: "Not Valid"}},
        {"name": "Battery Domain",      "offset": 2,  "length": 2,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
         "enum": {0: "Charge", 1: "Discharge", 2: "Standby", 3: "Not Valid"}},
        # Battery Errors — expanded to individual 1-bit flags
        {"name": "Err: Sngl Cell Over-Charge",    "offset": 8,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Err: Multi Cell Over-Charge",    "offset": 9,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Err: Sngl Cell Over-Discharge",  "offset": 10, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Err: Multi Cell Over-Discharge",  "offset": 11, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Err: Sngl Cell Over-Temp",       "offset": 12, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Err: Multi Cell Over-Temp",       "offset": 13, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Err: Cell Temp Critical",         "offset": 14, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Err: Battery Over-Charge",        "offset": 15, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Err: Battery Over-Discharge",     "offset": 16, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Err: Sngl String Over-Current",   "offset": 17, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Err: Multi String Over-Current",   "offset": 18, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "BMS Status",          "offset": 24, "length": 3,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
         "enum": {0: "Power ON", 1: "Standby", 2: "Operational", 3: "Maintenance", 4: "Self-Test", 5: "Safe", 7: "Not Valid"}},
        {"name": "Balance Status",      "offset": 27, "length": 2,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
         "enum": {0: "Inactive", 1: "Cell to Cell", 2: "Pack to Cell", 3: "Not Valid"}},
        # BMS Errors — expanded to individual 1-bit flags
        {"name": "Err: Balance System",              "offset": 32, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Err: Battery Monitoring",           "offset": 33, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
        {"name": "Battery SoC",         "offset": 48, "length": 8,  "scale": 0.5, "bias": 0, "unit": "%", "type": "numeric", "invalid": 0xFF},
        {"name": "Battery SoH",         "offset": 56, "length": 8,  "scale": 0.5, "bias": 0, "unit": "%", "type": "numeric", "invalid": 0xFF},
        {"name": "Rec. Charge Current", "offset": 64, "length": 8,  "scale": 0.5, "bias": 0, "unit": "%", "type": "numeric", "invalid": 0xFF},
        {"name": "Cell SoC Dispersion", "offset": 72, "length": 8,  "scale": 1.0, "bias": 0, "unit": "idx", "type": "numeric"},
        {"name": "Cell SoH Dispersion", "offset": 80, "length": 8,  "scale": 1.0, "bias": 0, "unit": "idx", "type": "numeric"},
        {"name": "Cell Temp Dispersion","offset": 88, "length": 8,  "scale": 1.0, "bias": 0, "unit": "idx", "type": "numeric"},
    ]

    # Feedback fields (SA 15-26, RT→BC) keyed by feedback code
    # Offsets are within data words AFTER the code word
    _ICD_FB_FIELDS = {
        0x10: {  # F16 - Get BMS Info
            "name": "BMS Info",
            "fields": [
                {"name": "BMS Status",     "offset": 0,  "length": 3,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
                 "enum": {0: "Power ON", 1: "Standby", 2: "Operational", 3: "Maintenance", 4: "Self-Test", 5: "Safe", 7: "Not Valid"}},
                {"name": "Balance Status", "offset": 3,  "length": 2,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
                 "enum": {0: "Inactive", 1: "Cell to Cell", 2: "Pack to Cell", 3: "Not Valid"}},
                {"name": "Err: Balance System",  "offset": 8,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Err: Battery Monitoring", "offset": 9,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
            ]
        },
        0x11: {  # F17 - Get Battery Info
            "name": "Battery Info",
            "fields": [
                {"name": "Err: Sngl Cell Over-Charge",    "offset": 0,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Err: Multi Cell Over-Charge",    "offset": 1,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Err: Sngl Cell Over-Discharge",  "offset": 2,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Err: Multi Cell Over-Discharge",  "offset": 3,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Err: Sngl Cell Over-Temp",       "offset": 4,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Err: Multi Cell Over-Temp",       "offset": 5,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Err: Cell Temp Critical",         "offset": 6,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Err: Battery Over-Charge",        "offset": 7,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Err: Battery Over-Discharge",     "offset": 8,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Err: Sngl String Over-Current",   "offset": 9,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Err: Multi String Over-Current",   "offset": 10, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag"},
                {"name": "Battery SoC",     "offset": 16, "length": 8,  "scale": 0.5, "bias": 0, "unit": "%", "type": "numeric", "invalid": 0xFF},
                {"name": "Battery SoH",     "offset": 24, "length": 8,  "scale": 0.5, "bias": 0, "unit": "%", "type": "numeric", "invalid": 0xFF},
                {"name": "Rec. Charge Curr.","offset": 32, "length": 8, "scale": 0.5, "bias": 0, "unit": "%", "type": "numeric", "invalid": 0xFF},
                {"name": "Battery Status",  "offset": 40, "length": 2,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
                 "enum": {0: "Nominal", 1: "Degraded", 2: "Alarm", 3: "Not Valid"}},
                {"name": "Battery Domain",  "offset": 42, "length": 2,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
                 "enum": {0: "Charge", 1: "Discharge", 2: "Standby", 3: "Not Valid"}},
            ]
        },
        0x12: {  # F18 - Get Cell Info
            "name": "Cell Info",
            "fields": [
                {"name": "Cell Voltage",     "offset": 0,  "length": 16, "scale": 0.5,  "bias": 0,    "unit": "mV",  "type": "numeric"},
                {"name": "Cell Current",     "offset": 16, "length": 16, "scale": 0.5,  "bias": 16384,"unit": "mA",  "type": "numeric"},
                {"name": "Cell Temperature", "offset": 32, "length": 16, "scale": 0.5,  "bias": 0,    "unit": "°C",  "type": "numeric"},
                {"name": "Cell SoC",         "offset": 48, "length": 8,  "scale": 0.5,  "bias": 0,    "unit": "%",   "type": "numeric", "invalid": 0xFF},
                {"name": "Cell SoH",         "offset": 56, "length": 8,  "scale": 0.5,  "bias": 0,    "unit": "%",   "type": "numeric", "invalid": 0xFF},
            ]
        },
        0x14: {  # F20 - Get Battery Advice
            "name": "Battery Advice",
            "fields": [
                {"name": "Rec. Charge Curr.","offset": 0,  "length": 8,  "scale": 0.5, "bias": 0, "unit": "%", "type": "numeric", "invalid": 0xFF},
            ]
        },
    }

    # Command fields (SA 15-26, BC→RT) keyed by command code
    # Offsets are within data words AFTER the code word
    _ICD_CMD_FIELDS = {
        0x00: {  # C00 - Set BMS Operation
            "name": "Set BMS Operation",
            "fields": [
                {"name": "BMS Op Mode",     "offset": 0, "length": 3, "scale": 1.0, "bias": 0, "unit": "", "type": "enum",
                 "enum": {0: "No Change", 1: "Standby", 2: "Operational", 3: "Maintenance", 4: "Self-Test", 5: "Safe"}},
                {"name": "Monitoring Sys",  "offset": 4, "length": 2, "scale": 1.0, "bias": 0, "unit": "", "type": "enum",
                 "enum": {0: "No Change", 1: "Enable", 2: "Disable", 3: "Safe"}},
                {"name": "Balancing Sys",   "offset": 6, "length": 2, "scale": 1.0, "bias": 0, "unit": "", "type": "enum",
                 "enum": {0: "No Change", 1: "Enable", 2: "Disable", 3: "Safe"}},
            ]
        },
        0x01: {  # C01 - Set Cell Operation
            "name": "Set Cell Operation",
            "fields": [
                {"name": "Cell Number",     "offset": 0,  "length": 16, "scale": 1.0, "bias": 0, "unit": "", "type": "numeric"},
                {"name": "Cell Balance",    "offset": 16, "length": 2,  "scale": 1.0, "bias": 0, "unit": "", "type": "enum",
                 "enum": {0: "No Change", 1: "Inhibit Balancing", 2: "Override Inhibit", 3: "Not Used"}},
            ]
        },
    }

    # SA → message type mapping
    _ICD_SA_MAP = {
        # RT→BC (Transmit)
        (3, "T"): {"type": "hk", "name": "HK Telemetry"},
        # BC→RT (Receive) SA 15-26 = Command Data Blocks
        (15, "R"): {"type": "cmd", "name": "Command Block 1"},
        (16, "R"): {"type": "cmd", "name": "Command Block 2"},
        (17, "R"): {"type": "cmd", "name": "Command Block 3"},
        (18, "R"): {"type": "cmd", "name": "Command Block 4"},
        (19, "R"): {"type": "cmd", "name": "Command Block 5"},
        (20, "R"): {"type": "cmd", "name": "Command Block 6"},
        (21, "R"): {"type": "cmd", "name": "Command Block 7"},
        (22, "R"): {"type": "cmd", "name": "Command Block 8"},
        (23, "R"): {"type": "cmd", "name": "Command Block 9"},
        (24, "R"): {"type": "cmd", "name": "Command Block 10"},
        (25, "R"): {"type": "cmd", "name": "Command Block 11"},
        (26, "R"): {"type": "cmd", "name": "Command Block 12"},
        # RT→BC (Transmit) SA 15-26 = Feedback Data Blocks
        (15, "T"): {"type": "fb", "name": "Feedback Block 1"},
        (16, "T"): {"type": "fb", "name": "Feedback Block 2"},
        (17, "T"): {"type": "fb", "name": "Feedback Block 3"},
        (18, "T"): {"type": "fb", "name": "Feedback Block 4"},
        (19, "T"): {"type": "fb", "name": "Feedback Block 5"},
        (20, "T"): {"type": "fb", "name": "Feedback Block 6"},
        (21, "T"): {"type": "fb", "name": "Feedback Block 7"},
        (22, "T"): {"type": "fb", "name": "Feedback Block 8"},
        (23, "T"): {"type": "fb", "name": "Feedback Block 9"},
        (24, "T"): {"type": "fb", "name": "Feedback Block 10"},
        (25, "T"): {"type": "fb", "name": "Feedback Block 11"},
        (26, "T"): {"type": "fb", "name": "Feedback Block 12"},
        # HK Telemetry (SA 3, RT→BC) also via Sync
        (2, "T"):  {"type": "sync", "name": "Sync Data"},
        (3, "R"):  {"type": "raw", "name": "HK Telemetry (BC→RT)"},
    }

    # ── 1553 Bus Monitor Log Support ──

    @staticmethod
    def _extract_1553_bits(words, offset, length):
        """Extract a bit field from concatenated 16-bit words (LSB-first).
        words: list of int (16-bit values)
        offset: bit offset from LSB of word 0
        length: number of bits to extract
        Returns: unsigned integer value."""
        big_val = 0
        for i, w in enumerate(words):
            big_val |= (w & 0xFFFF) << (i * 16)
        mask = (1 << length) - 1
        return (big_val >> offset) & mask

    @staticmethod
    def _parse_1553_cw(cw_str):
        """Parse command word string like '(03,T,03,06)' or '1C66 (03,T,03,06)'.
        Returns dict {rt, tr, sa, wc} or None."""
        m = re.search(r'\((\d+),([TR]),(\d+),(\d+)\)', cw_str)
        if not m:
            return None
        return {
            "rt": int(m.group(1)),
            "tr": m.group(2),
            "sa": int(m.group(3)),
            "wc": int(m.group(4)),
        }

    def _is_1553_log(self, filepath: str) -> bool:
        """Check if a file is a CoPilot 1553 Bus Monitor export."""
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                first_line = f.readline().strip()
                return first_line.startswith("CoPilot -- Formatted Monitor Record Export")
        except Exception:
            return False

    def _scan_1553_msg_types(self, filepath: str):
        """Scan a 1553 log to discover message types and their CW patterns.
        Returns list of {sa, tr, msg_name, cw_str, count, sample_words}."""
        types = {}
        current_cw = None
        current_msg = ""
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                for line in f:
                    stripped = line.strip()
                    if "Msg:" in stripped:
                        m = re.search(r'Msg:\s*(.+?)(?:\s+RT:|$)', stripped)
                        current_msg = m.group(1).strip() if m else ""
                    elif stripped.startswith("| Cwd1"):
                        cw = self._parse_1553_cw(stripped)
                        if cw:
                            current_cw = cw
                    elif stripped.startswith("0x") and current_cw:
                        key = (current_cw["sa"], current_cw["tr"])
                        if key not in types:
                            words = [int(w, 16) for w in stripped.split() if w.startswith("0x")]
                            types[key] = {
                                "sa": current_cw["sa"], "tr": current_cw["tr"],
                                "wc": current_cw["wc"], "msg_name": current_msg,
                                "count": 0, "sample_words": words,
                            }
                        types[key]["count"] += 1
                        current_cw = None
                        current_msg = ""
        except Exception:
            pass
        return list(types.values())

    def _get_1553_columns(self, filepath: str):
        """Return selectable columns for a 1553 log using ICD decoding.
        Returns list of {index, name, unit, _icd_*} for QML column selector."""
        msg_types = self._scan_1553_msg_types(filepath)
        columns = []
        idx = 0

        for mt in msg_types:
            sa, tr = mt["sa"], mt["tr"]
            sa_info = self._ICD_SA_MAP.get((sa, tr))

            if sa_info and sa_info["type"] == "hk":
                # HK Telemetry — decoded fields
                for fi, field in enumerate(self._ICD_HK_FIELDS):
                    unit = field["unit"]
                    if not unit and field["type"] == "flag":
                        unit = "0/1"
                    columns.append({
                        "index": idx,
                        "name": f"[HK] {field['name']}",
                        "unit": unit,
                        "_icd_msg": "hk", "_icd_sa": sa, "_icd_tr": tr,
                        "_icd_field_idx": fi,
                    })
                    idx += 1

            elif sa_info and sa_info["type"] == "fb":
                # Feedback — decode using first data word as code
                sample = mt.get("sample_words", [])
                if sample:
                    code = sample[0]
                    fb_def = self._ICD_FB_FIELDS.get(code)
                    if fb_def:
                        for fi, field in enumerate(fb_def["fields"]):
                            unit = field["unit"]
                            if not unit and field["type"] == "flag":
                                unit = "0/1"
                            columns.append({
                                "index": idx,
                                "name": f"[FB:{fb_def['name']}] {field['name']}",
                                "unit": unit,
                                "_icd_msg": "fb", "_icd_sa": sa, "_icd_tr": tr,
                                "_icd_code": code, "_icd_field_idx": fi,
                            })
                            idx += 1

            elif sa_info and sa_info["type"] == "cmd":
                # Command — decode using first data word as code
                sample = mt.get("sample_words", [])
                if sample:
                    code = sample[0]
                    cmd_def = self._ICD_CMD_FIELDS.get(code)
                    if cmd_def:
                        for fi, field in enumerate(cmd_def["fields"]):
                            unit = field["unit"]
                            if not unit and field["type"] == "flag":
                                unit = "0/1"
                            columns.append({
                                "index": idx,
                                "name": f"[CMD:{cmd_def['name']}] {field['name']}",
                                "unit": unit,
                                "_icd_msg": "cmd", "_icd_sa": sa, "_icd_tr": tr,
                                "_icd_code": code, "_icd_field_idx": fi,
                            })
                            idx += 1

            # Add raw word columns only for unknown/undecodable message types
            if not sa_info or sa_info["type"] in ("raw", "sync"):
                n_words = len(mt.get("sample_words", []))
                for wi in range(n_words):
                    label = mt.get("msg_name", f"SA{sa}")
                    columns.append({
                        "index": idx,
                        "name": f"[{label}] Word {wi} (raw)",
                        "unit": "hex",
                        "_icd_msg": "raw", "_icd_sa": sa, "_icd_tr": tr,
                        "_icd_word": wi,
                    })
                    idx += 1

        # Cache the column map for use in _load_1553_data
        self._1553_col_map = {c["index"]: c for c in columns}
        return columns

    def _parse_1553_timestamp(self, ts_str: str) -> float:
        """Parse 1553 timestamp like 'DDD:HH:MM:SS,microseconds' to total seconds."""
        ts_str = ts_str.strip()
        main, _, micro = ts_str.partition(",")
        parts = main.split(":")
        if len(parts) != 4:
            return float("nan")
        days = int(parts[0])
        hours = int(parts[1])
        minutes = int(parts[2])
        seconds = int(parts[3])
        micro_sec = int(micro) if micro else 0
        return days * 86400 + hours * 3600 + minutes * 60 + seconds + micro_sec / 1_000_000

    def _decode_1553_field(self, words, field_def):
        """Decode a single ICD field from data words.
        Returns scaled numeric value, or raw int for enums/bitfields."""
        raw = self._extract_1553_bits(words, field_def["offset"], field_def["length"])
        if field_def["type"] == "numeric":
            if "invalid" in field_def and raw == field_def["invalid"]:
                return float("nan")
            return raw * field_def["scale"] + field_def["bias"]
        return float(raw)

    def _load_1553_data(self, filepath: str, columns):
        """Parse a CoPilot 1553 Bus Monitor export with ICD decoding.
        columns: list of column indices (from _get_1553_columns).
        Returns {x, y, series, error}."""
        if isinstance(columns, int):
            columns = [columns]

        # Ensure column map exists
        col_map = getattr(self, "_1553_col_map", None)
        if not col_map:
            self._get_1553_columns(filepath)
            col_map = getattr(self, "_1553_col_map", {})

        # Group columns by (sa, tr) for efficient filtering
        col_defs = []
        for c in columns:
            cdef = col_map.get(c)
            if not cdef:
                # Fallback: raw word column
                cdef = {"_icd_msg": "raw", "_icd_sa": -1, "_icd_tr": "", "_icd_word": c, "name": f"Word {c}", "unit": "hex"}
            col_defs.append(cdef)

        # Parse the log
        x_data = []
        series_data = [[] for _ in columns]
        t0 = None
        current_time = None
        current_sa = None
        current_tr = None

        try:
            with open(filepath, "r", encoding="utf-8") as f:
                for line in f:
                    stripped = line.strip()
                    if stripped.startswith("T="):
                        current_time = self._parse_1553_timestamp(stripped[2:])
                        continue
                    if stripped.startswith("| Cwd1"):
                        cw = self._parse_1553_cw(stripped)
                        if cw:
                            current_sa = cw["sa"]
                            current_tr = cw["tr"]
                        continue
                    if stripped.startswith("0x"):
                        if current_time is None:
                            continue
                        words_hex = stripped.split()
                        words = []
                        for w in words_hex:
                            try:
                                words.append(int(w, 16))
                            except ValueError:
                                break

                        # Process each requested column
                        has_data = False
                        values = [float("nan")] * len(columns)
                        for ci, cdef in enumerate(col_defs):
                            msg_type = cdef.get("_icd_msg", "raw")
                            target_sa = cdef.get("_icd_sa", -1)
                            target_tr = cdef.get("_icd_tr", "")

                            # Filter: only process matching message type
                            if target_sa >= 0 and (current_sa != target_sa or current_tr != target_tr):
                                continue

                            if msg_type == "hk":
                                fi = cdef.get("_icd_field_idx", 0)
                                if fi < len(self._ICD_HK_FIELDS):
                                    field = self._ICD_HK_FIELDS[fi]
                                    values[ci] = self._decode_1553_field(words, field)
                                    has_data = True

                            elif msg_type == "fb":
                                code = cdef.get("_icd_code", -1)
                                if words and words[0] == code:
                                    fb_def = self._ICD_FB_FIELDS.get(code)
                                    if fb_def:
                                        fi = cdef.get("_icd_field_idx", 0)
                                        if fi < len(fb_def["fields"]):
                                            field = fb_def["fields"][fi]
                                            # Skip code word, decode from data words
                                            data_words = words[1:]
                                            values[ci] = self._decode_1553_field(data_words, field)
                                            has_data = True

                            elif msg_type == "cmd":
                                code = cdef.get("_icd_code", -1)
                                if words and words[0] == code:
                                    cmd_def = self._ICD_CMD_FIELDS.get(code)
                                    if cmd_def:
                                        fi = cdef.get("_icd_field_idx", 0)
                                        if fi < len(cmd_def["fields"]):
                                            field = cmd_def["fields"][fi]
                                            data_words = words[1:]
                                            values[ci] = self._decode_1553_field(data_words, field)
                                            has_data = True

                            elif msg_type == "raw":
                                wi = cdef.get("_icd_word", 0)
                                if wi < len(words):
                                    values[ci] = float(words[wi])
                                    has_data = True

                        if has_data:
                            if t0 is None:
                                t0 = current_time
                            x_data.append(current_time - t0)
                            for ci, v in enumerate(values):
                                series_data[ci].append(v)

                        current_time = None
                        current_sa = None
                        current_tr = None

            # Build series metadata
            series = []
            for ci, cdef in enumerate(col_defs):
                series.append({
                    "y": series_data[ci],
                    "name": cdef.get("name", f"Col {columns[ci]}"),
                    "unit": cdef.get("unit", ""),
                })

            return {
                "x": x_data,
                "y": series_data[0] if series_data else [],
                "series": series,
                "error": ""
            }
        except Exception as e:
            return {"x": [], "y": [], "series": [], "error": str(e)}

    @Slot(str, result="QVariantMap")
    def analyze1553(self, graph_id: str):
        """Full analysis of a 1553 bus monitor log.
        Returns {stats: {...}, changes: [...], total_records: int, error: str}."""
        meta = self._meta.get(graph_id)
        if not meta:
            return {"stats": {}, "changes": [], "total_records": 0, "error": "Graph not found"}
        log_file = meta.get("log_file", "")
        if not log_file or not os.path.exists(log_file):
            return {"stats": {}, "changes": [], "total_records": 0, "error": "File not found"}

        records = []
        raw_lines = []        # all lines from the file
        current_rec = {}
        try:
            with open(log_file, "r", encoding="utf-8") as f:
                for line_no, line in enumerate(f):
                    raw = line.rstrip()
                    raw_lines.append(raw)
                    stripped = raw.strip()
                    if stripped.startswith("Record:"):
                        if current_rec.get("num") is not None:
                            records.append(current_rec)
                        current_rec = {"num": int(stripped.split(":")[1].strip()),
                                       "line_no": line_no}
                    elif stripped.startswith("T="):
                        current_rec["time"] = self._parse_1553_timestamp(stripped[2:])
                        current_rec["time_str"] = stripped[2:]
                    elif stripped.startswith("dT="):
                        current_rec["dt_str"] = stripped[3:]
                        current_rec["dt"] = self._parse_1553_timestamp(stripped[3:])
                    elif "Msg:" in stripped:
                        m = re.search(r'Msg:\s*(.+?)\s+(RT:\s*\S+)', stripped)
                        if m:
                            current_rec["msg"] = m.group(1).strip()
                            current_rec["rt"] = m.group(2).strip()
                        else:
                            m2 = re.search(r'Msg:\s*(.+)', stripped)
                            current_rec["msg"] = m2.group(1).strip() if m2 else ""
                    elif "Bus:" in stripped:
                        m = re.search(r'Bus:\s*(\S+)', stripped)
                        current_rec["bus"] = m.group(1) if m else ""
                    elif "Warn:" in stripped:
                        mw = re.search(r'Warn:\s*(\S+)', stripped)
                        me = re.search(r'Error:\s*(\S+)', stripped)
                        current_rec["warn"] = mw.group(1) if mw else "n/a"
                        current_rec["error"] = me.group(1) if me else "n/a"
                    elif stripped.startswith("| Cwd1"):
                        cw = self._parse_1553_cw(stripped)
                        if cw:
                            current_rec["cw"] = cw
                    elif stripped.startswith("0x"):
                        current_rec["words"] = stripped.split()
                        # Parse integer words for ICD decoding
                        current_rec["words_int"] = []
                        for w in current_rec["words"]:
                            try:
                                current_rec["words_int"].append(int(w, 16))
                            except ValueError:
                                current_rec["words_int"].append(0)
                if current_rec.get("num") is not None:
                    records.append(current_rec)
        except Exception as e:
            return {"stats": {}, "changes": [], "total_records": 0, "error": str(e)}

        if not records:
            return {"stats": {}, "changes": [], "total_records": 0, "error": "No records found"}

        # ── Stats ──
        total = len(records)
        t0 = records[0].get("time", 0)
        t_last = records[-1].get("time", 0)
        duration = t_last - t0
        hours = int(duration // 3600)
        mins = int((duration % 3600) // 60)
        secs = int(duration % 60)
        duration_str = f"{hours:02d}:{mins:02d}:{secs:02d}"

        msg_counts = {}
        error_count = 0
        warn_count = 0
        dt_values = []
        for r in records:
            msg = r.get("msg", "Unknown")
            msg_counts[msg] = msg_counts.get(msg, 0) + 1
            if r.get("error", "n/a") != "n/a":
                error_count += 1
            if r.get("warn", "n/a") != "n/a":
                warn_count += 1
            dt = r.get("dt", 0)
            if dt > 0:
                dt_values.append(dt)

        msg_list = [{"type": k, "count": v} for k, v in sorted(msg_counts.items(), key=lambda x: -x[1])]
        avg_dt = sum(dt_values) / len(dt_values) if dt_values else 0
        max_dt = max(dt_values) if dt_values else 0
        min_dt = min(dt_values) if dt_values else 0

        stats = {
            "total": total,
            "duration": duration_str,
            "duration_s": round(duration, 2),
            "msg_types": msg_list,
            "errors": error_count,
            "warnings": warn_count,
            "avg_dt": round(avg_dt, 6),
            "max_dt": round(max_dt, 6),
            "min_dt": round(min_dt, 6),
        }

        # ── ICD Decoded HK: build index of HK records ──
        hk_indices = []
        for i, r in enumerate(records):
            cw = r.get("cw")
            if cw and cw.get("sa") == 3 and cw.get("tr") == "T" and r.get("words_int"):
                hk_indices.append(i)
        stats["hk_count"] = len(hk_indices)

        # ── Changes (where data words differ from previous) ──
        changes = []
        prev_words = None
        prev_rec = None
        for r in records:
            words = r.get("words", [])
            if prev_words is not None and words != prev_words:
                diffs = []
                for wi in range(max(len(words), len(prev_words))):
                    old_w = prev_words[wi] if wi < len(prev_words) else "-"
                    new_w = words[wi] if wi < len(words) else "-"
                    if old_w != new_w:
                        diffs.append({"word": wi, "old": old_w, "new": new_w})
                t = r.get("time", 0) - t0
                change_entry = {
                    "record": r.get("num", 0),
                    "time": round(t, 3),
                    "time_str": self._format_seconds(t),
                    "msg": r.get("msg", ""),
                    "diffs": diffs,
                    "words": words,
                }
                # Add ICD-decoded diff for HK records
                cw = r.get("cw")
                wi_new = r.get("words_int", [])
                wi_old = prev_rec.get("words_int", []) if prev_rec else []
                if cw and cw.get("sa") == 3 and cw.get("tr") == "T" and wi_new and wi_old:
                    decoded_diffs = []
                    for field in self._ICD_HK_FIELDS:
                        old_raw = self._extract_1553_bits(wi_old, field["offset"], field["length"])
                        new_raw = self._extract_1553_bits(wi_new, field["offset"], field["length"])
                        if old_raw != new_raw:
                            if field["type"] == "enum":
                                enums = field.get("enum", {})
                                decoded_diffs.append({
                                    "field": field["name"],
                                    "old": enums.get(old_raw, str(old_raw)),
                                    "new": enums.get(new_raw, str(new_raw)),
                                })
                            elif field["type"] == "flag":
                                decoded_diffs.append({
                                    "field": field["name"],
                                    "old": "YES" if old_raw else "no",
                                    "new": "YES" if new_raw else "no",
                                })
                            elif field["type"] == "numeric":
                                old_val = self._decode_1553_field(wi_old, field)
                                new_val = self._decode_1553_field(wi_new, field)
                                u = field.get("unit", "")
                                decoded_diffs.append({
                                    "field": field["name"],
                                    "old": f"{old_val:.1f}{u}",
                                    "new": f"{new_val:.1f}{u}",
                                })
                    change_entry["decoded_diffs"] = decoded_diffs
                changes.append(change_entry)
            prev_words = words
            prev_rec = r

        # Cache records for table pagination and HK navigation
        self._1553_cache = {
            "graph_id": graph_id, "records": records, "t0": t0,
            "hk_indices": hk_indices, "raw_lines": raw_lines,
        }

        return {
            "stats": stats,
            "changes": changes[:500],  # limit to avoid huge QML payload
            "total_changes": len(changes),
            "total_records": total,
            "hk_count": len(hk_indices),
            "error": ""
        }

    @Slot(str, int, result="QVariant")
    def getHKSnapshot(self, graph_id: str, hk_index: int):
        """Return decoded HK fields for the Nth HK record.
        Returns {fields: [...], record: int, time_str: str, time_s: float}."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return {"fields": [], "record": 0, "time_str": "", "time_s": 0}

        hk_indices = cache.get("hk_indices", [])
        if not hk_indices or hk_index < 0 or hk_index >= len(hk_indices):
            return {"fields": [], "record": 0, "time_str": "", "time_s": 0}

        rec_idx = hk_indices[hk_index]
        r = cache["records"][rec_idx]
        t0 = cache["t0"]
        wi = r.get("words_int", [])
        t = r.get("time", 0) - t0

        # Previous record for change detection
        prev_wi = None
        if hk_index > 0:
            prev_rec_idx = hk_indices[hk_index - 1]
            prev_wi = cache["records"][prev_rec_idx].get("words_int", [])

        fields = []
        for field in self._ICD_HK_FIELDS:
            raw = self._extract_1553_bits(wi, field["offset"], field["length"])
            decoded = self._decode_1553_field(wi, field)
            entry = {"name": field["name"], "raw": raw, "type": field["type"]}
            if field["type"] == "enum":
                entry["value"] = field.get("enum", {}).get(raw, f"Unknown({raw})")
            elif field["type"] == "flag":
                entry["value"] = "YES" if raw else "no"
            elif field["type"] == "numeric":
                entry["value"] = f"{decoded:.1f}" if decoded == decoded else "Not Valid"
                if field.get("unit"):
                    entry["value"] += f" {field['unit']}"
            entry["raw_hex"] = f"0x{raw:02X}"

            # Change detection vs previous record
            changed = False
            if prev_wi is not None:
                prev_raw = self._extract_1553_bits(prev_wi, field["offset"], field["length"])
                changed = (raw != prev_raw)
            entry["changed"] = changed

            # Tooltip with field metadata
            tip_parts = []
            if field["type"] == "enum":
                tip_parts.append("Tipo: Enumeración")
                vals = ", ".join(f"{v}={k}" for k, v in sorted(field.get("enum", {}).items()))
                tip_parts.append(f"Valores: {vals}")
            elif field["type"] == "flag":
                tip_parts.append("Tipo: Flag (0=no, 1=YES)")
            elif field["type"] == "numeric":
                tip_parts.append("Tipo: Numérico")
                tip_parts.append(f"Escala: ×{field.get('scale', 1)}")
                if field.get("unit"):
                    tip_parts.append(f"Unidad: {field['unit']}")
                if "invalid" in field:
                    tip_parts.append(f"Valor inválido: 0x{field['invalid']:02X}")
            tip_parts.append(f"Offset: bit {field['offset']}, {field['length']} bits")
            word_idx = field["offset"] // 16
            tip_parts.append(f"Palabra: DW{word_idx}")
            entry["tooltip"] = "\n".join(tip_parts)

            fields.append(entry)

        return {
            "fields": fields,
            "record": r.get("num", 0),
            "time_str": self._format_seconds(t),
            "time_s": round(t, 3),
            "hk_index": hk_index,
            "hk_total": len(hk_indices),
        }

    @Slot(str, int, result="QVariant")
    def getRawLogContext(self, graph_id: str, hk_index: int):
        """Return the record index in the raw log for a given HK index.
        Returns {record_line: int, total_lines: int}."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return {"record_line": 0, "total_lines": 0}
        hk_indices = cache.get("hk_indices", [])
        if not hk_indices or hk_index < 0 or hk_index >= len(hk_indices):
            return {"record_line": 0, "total_lines": len(cache.get("raw_lines", []))}
        rec_idx = hk_indices[hk_index]
        rec = cache["records"][rec_idx]
        return {
            "record_line": rec.get("line_no", 0),
            "total_lines": len(cache.get("raw_lines", [])),
        }

    @Slot(str, int, int, result="QVariantList")
    def getRawLogPage(self, graph_id: str, start_line: int, count: int):
        """Return a list of raw log lines [{line_no, text, is_record_start, is_hk}].
        Used for the raw log viewer."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return []
        raw_lines = cache.get("raw_lines", [])
        total = len(raw_lines)
        start_line = max(0, min(start_line, total - 1))
        end = min(start_line + count, total)

        # Build set of HK record start lines for highlighting
        hk_rec_lines = set()
        hk_indices = cache.get("hk_indices", [])
        records = cache["records"]
        for hi in hk_indices:
            ln = records[hi].get("line_no")
            if ln is not None:
                hk_rec_lines.add(ln)

        # Build set of all record start lines
        rec_start_lines = set()
        for r in records:
            ln = r.get("line_no")
            if ln is not None:
                rec_start_lines.add(ln)

        result = []
        for i in range(start_line, end):
            result.append({
                "line_no": i,
                "text": raw_lines[i],
                "is_record_start": i in rec_start_lines,
                "is_hk": i in hk_rec_lines,
            })
        return result

    @Slot(str, result=int)
    def getRawLogTotalLines(self, graph_id: str) -> int:
        """Return total number of raw lines in the log file."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            return 0
        return len(cache.get("raw_lines", []))

    @Slot(str, int, result=int)
    def getHKIndexFromRawLine(self, graph_id: str, line_no: int) -> int:
        """Dado un número de línea cruda, devuelve el índice HK más cercano anterior o igual."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return -1
        hk_indices = cache.get("hk_indices", [])
        records = cache.get("records", [])
        if not hk_indices or not records:
            return -1
        best_idx = -1
        best_line = -1
        for i, rec_idx in enumerate(hk_indices):
            rec = records[rec_idx]
            ln = rec.get("line_no", -1)
            if ln <= line_no and ln > best_line:
                best_idx = i
                best_line = ln
        return best_idx

    # Color palette for bit-map field visualization (22 fields max)
    _FIELD_COLORS = [
        "#06b6d4", "#f59e0b", "#10b981", "#ef4444", "#8b5cf6",
        "#ec4899", "#14b8a6", "#f97316", "#6366f1", "#84cc16",
        "#e879f9", "#22d3ee", "#fb923c", "#a78bfa", "#34d399",
        "#fbbf24", "#f87171", "#c084fc", "#2dd4bf", "#facc15",
        "#818cf8", "#4ade80",
    ]

    @Slot(str, int, result="QVariant")
    def getBitMapData(self, graph_id: str, hk_index: int):
        """Return bit-map data for the HK record at hk_index.
        Returns {words: [{hex, bits: [{value, field_idx, field_name, field_color, is_reserved, offset}]}],
                 fields: [{name, color, offset, length, type}], total_bits: int}."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return {"words": [], "fields": [], "total_bits": 0}

        hk_indices = cache.get("hk_indices", [])
        if not hk_indices or hk_index < 0 or hk_index >= len(hk_indices):
            return {"words": [], "fields": [], "total_bits": 0}

        rec_idx = hk_indices[hk_index]
        r = cache["records"][rec_idx]
        wi = r.get("words_int", [])

        # Build bit-to-field mapping for 144 bits (9 words × 16 bits)
        n_words = max(len(wi), 9)
        total_bits = n_words * 16
        bit_field_map = [-1] * total_bits  # -1 = reserved

        fields_info = []
        for fi, field in enumerate(self._ICD_HK_FIELDS):
            off = field["offset"]
            length = field["length"]
            color = self._FIELD_COLORS[fi % len(self._FIELD_COLORS)]
            # Decode the field value
            raw = self._extract_1553_bits(wi, off, length)
            if field["type"] == "enum":
                decoded = field.get("enum", {}).get(raw, f"Unknown({raw})")
            elif field["type"] == "flag":
                decoded = "YES" if raw else "no"
            elif field["type"] == "numeric":
                val = self._decode_1553_field(wi, field)
                unit = field.get("unit", "")
                decoded = f"{val:.1f} {unit}".strip() if val == val else "Not Valid"
            else:
                decoded = str(raw)
            fields_info.append({
                "name": field["name"], "color": color,
                "offset": off, "length": length, "type": field["type"],
                "decoded": decoded, "raw_hex": f"0x{raw:02X}",
            })
            for b in range(length):
                if off + b < total_bits:
                    bit_field_map[off + b] = fi

        # Build per-word data
        words_data = []
        for w_idx in range(n_words):
            word_val = wi[w_idx] if w_idx < len(wi) else 0
            hex_str = f"0x{word_val:04X}"
            bits = []
            for b in range(16):
                global_bit = w_idx * 16 + b
                # LSB-first: bit 0 = LSB of the word (matches _extract_1553_bits)
                bit_val = (word_val >> b) & 1
                fi = bit_field_map[global_bit] if global_bit < total_bits else -1
                bits.append({
                    "value": bit_val,
                    "field_idx": fi,
                    "field_name": self._ICD_HK_FIELDS[fi]["name"] if fi >= 0 else "Reserved",
                    "field_color": self._FIELD_COLORS[fi % len(self._FIELD_COLORS)] if fi >= 0 else "#555555",
                    "field_decoded": fields_info[fi]["decoded"] if fi >= 0 else "",
                    "field_type": fields_info[fi]["type"] if fi >= 0 else "",
                    "is_reserved": fi < 0,
                    "offset": global_bit,
                })
            words_data.append({"hex": hex_str, "bits": bits, "word_index": w_idx})

        return {"words": words_data, "fields": fields_info, "total_bits": total_bits}

    @Slot(str, int, result="QVariant")
    def getHKTimeSeries(self, graph_id: str, max_points: int = 500):
        """Return downsampled time-series for each HK field.
        Returns {series: [{name, type, values: [float]}], count: int}.
        For enum/flag: raw int value. For numeric: decoded float."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return {"series": [], "count": 0}

        # Check cache
        ts_cache = cache.get("hk_timeseries")
        if ts_cache and ts_cache.get("max_points") == max_points:
            return ts_cache["data"]

        hk_indices = cache.get("hk_indices", [])
        records = cache["records"]
        n_hk = len(hk_indices)
        if n_hk == 0:
            return {"series": [], "count": 0}

        # Downsample: pick evenly spaced indices
        if n_hk <= max_points:
            sample_hk = list(range(n_hk))
        else:
            step = n_hk / max_points
            sample_hk = [int(i * step) for i in range(max_points)]
            if sample_hk[-1] != n_hk - 1:
                sample_hk.append(n_hk - 1)

        fields = self._ICD_HK_FIELDS
        n_fields = len(fields)
        # Pre-allocate per-field value lists
        field_values = [[] for _ in range(n_fields)]

        for si in sample_hk:
            rec_idx = hk_indices[si]
            wi = records[rec_idx].get("words_int", [])
            for fi, field in enumerate(fields):
                raw = self._extract_1553_bits(wi, field["offset"], field["length"])
                if field["type"] == "numeric":
                    val = self._decode_1553_field(wi, field)
                    # NaN check — use -1 sentinel for sparkline
                    if val != val:
                        val = -1.0
                    field_values[fi].append(float(val))
                else:
                    # enum / flag: use raw int
                    field_values[fi].append(float(raw))

        series = []
        for fi, field in enumerate(fields):
            series.append({
                "name": field["name"],
                "type": field["type"],
                "values": field_values[fi],
            })

        result = {"series": series, "count": len(sample_hk), "total_hk": n_hk}
        cache["hk_timeseries"] = {"max_points": max_points, "data": result}
        return result

    def _format_seconds(self, total_s: float) -> str:
        """Format seconds to HH:MM:SS.mmm"""
        h = int(total_s // 3600)
        m = int((total_s % 3600) // 60)
        s = total_s % 60
        return f"{h:02d}:{m:02d}:{s:06.3f}"

    # ── Instrument CSV Support ──

    def _find_header_row(self, filepath: str):
        """Find the header row in an instrument CSV.
        Returns (header_line_index, headers_list, separator) or (None, None, None).
        Detects tab or semicolon separators automatically."""
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                for i, line in enumerate(f):
                    line = line.strip()
                    if not line:
                        continue
                    # Try tab first, then semicolon
                    for sep in ["\t", ";"]:
                        cols = line.split(sep)
                        lower_cols = [c.strip().lower() for c in cols]
                        if len(cols) >= 3 and ("time" in lower_cols or "timestamp" in lower_cols):
                            return i, [c.strip() for c in cols], sep
        except Exception:
            pass
        return None, None, None

    def _parse_timestamp(self, ts_str: str) -> float:
        """Parse instrument timestamp to seconds from epoch.
        Handles formats like '7/14/2025 09:43:10:178' and '11.03.2025 12:27:37.833'."""
        ts_str = ts_str.strip()
        # Handle milliseconds separated by last colon
        # Convert '7/14/2025 09:43:10:178' → '7/14/2025 09:43:10.178'
        parts = ts_str.rsplit(":", 1)
        if len(parts) == 2 and len(parts[1]) == 3 and parts[1].isdigit():
            ts_str = parts[0] + "." + parts[1]

        for fmt in [
            "%d.%m.%Y %H:%M:%S.%f",
            "%d.%m.%Y %H:%M:%S",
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

    @staticmethod
    def _parse_european_float(val: str) -> float:
        """Parse a float that may use European decimal comma (e.g. '25,60' → 25.60)."""
        val = val.strip()
        # European: comma as decimal, no dot thousands → replace comma with dot
        if "," in val and "." not in val:
            val = val.replace(",", ".")
        return float(val)

    def _load_multicol_data(self, filepath: str, columns):
        """Load data from a multi-column instrument CSV.
        columns can be a single int or a list of ints.
        X = timestamp (seconds from first sample).
        Returns {x, y, series, error}. 'y' is first series for compat.
        'series' is list of {y, name, unit} for each column."""
        if isinstance(columns, int):
            columns = [columns]

        header_idx, headers, sep = self._find_header_row(filepath)
        if header_idx is None:
            return {"x": [], "y": [], "series": [], "error": "Could not find header row"}

        # Detect the first header line text to skip repeated headers
        header_line_start = headers[0].lower()

        # Find the Time column index
        time_col = -1
        for ci, h in enumerate(headers):
            if h.lower() in ("time", "timestamp"):
                time_col = ci
                break
        if time_col < 0:
            return {"x": [], "y": [], "series": [], "error": "No Time column found"}

        # Prepare series containers
        x_data = []
        series_data = [[] for _ in columns]
        t0 = None
        max_col = max(max(columns), time_col)

        try:
            with open(filepath, "r", encoding="utf-8") as f:
                for i, line in enumerate(f):
                    if i <= header_idx:
                        continue
                    line = line.strip()
                    if not line:
                        continue
                    # Skip repeated header lines within the file
                    if line.lower().startswith(header_line_start):
                        continue
                    cols = line.split(sep)
                    if len(cols) <= max_col:
                        continue
                    try:
                        ts = self._parse_timestamp(cols[time_col])
                    except (ValueError, IndexError):
                        continue
                    values = []
                    skip = False
                    for c in columns:
                        raw = cols[c].strip()
                        if raw.upper() in ("N/A", "", "-"):
                            skip = True
                            break
                        try:
                            values.append(self._parse_european_float(raw))
                        except (ValueError, IndexError):
                            skip = True
                            break
                    if skip:
                        continue
                    if t0 is None:
                        t0 = ts
                    x_data.append(ts - t0)
                    for si, v in enumerate(values):
                        series_data[si].append(v)

            # Build series metadata
            series = []
            for si, c in enumerate(columns):
                h = headers[c] if c < len(headers) else ""
                m = re.match(r'.*<(.+?)>\s*\((.+?)\)', h)
                name = m.group(1).strip() if m else h
                unit = m.group(2).strip() if m else ""
                series.append({"y": series_data[si], "name": name, "unit": unit})

            return {
                "x": x_data,
                "y": series_data[0] if series_data else [],
                "series": series,
                "error": ""
            }
        except Exception as e:
            return {"x": [], "y": [], "series": [], "error": str(e)}

    @Slot(str, result="QVariantList")
    def getLogColumns(self, filepath: str):
        """Detect if a log file is a multi-column instrument CSV or 1553 log.
        Returns a list of {index, name, unit} for plottable data columns,
        or an empty list if it's a simple 2-column CSV."""

        # Check for 1553 Bus Monitor format
        if self._is_1553_log(filepath):
            return self._get_1553_columns(filepath)

        # Check for MobaXterm COM serial log
        if self._is_com_log(filepath):
            return self._get_com_columns(filepath)

        header_idx, headers, sep = self._find_header_row(filepath)
        if header_idx is None or len(headers) < 3:
            return []

        # Sample a few data rows to determine which columns are numeric
        numeric_cols = set(range(len(headers)))
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                sampled = 0
                for idx, line in enumerate(f):
                    if idx <= header_idx:
                        continue
                    line = line.strip()
                    if not line or line.lower().startswith(headers[0].lower()):
                        continue  # skip empty and repeated headers
                    cols = line.split(sep)
                    for ci in list(numeric_cols):
                        if ci >= len(cols):
                            numeric_cols.discard(ci)
                            continue
                        raw = cols[ci].strip().upper()
                        if raw in ("N/A", "", "-"):
                            continue  # inconclusive, keep
                        try:
                            self._parse_european_float(raw)
                        except ValueError:
                            numeric_cols.discard(ci)
                    sampled += 1
                    if sampled >= 5:
                        break
        except Exception:
            pass

        columns = []
        for ci, h in enumerate(headers):
            hl = h.lower()
            # Skip non-data columns
            if hl in ("scan", "time", "timestamp", "") or hl.startswith("alarm"):
                continue
            # Skip columns that aren't numeric
            if ci not in numeric_cols:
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
        columns = meta.get("columns", [])
        fmt = meta.get("format", "")

        # 1553 mode: x=seconds, y=per-field unit from ICD
        if fmt == "1553" or ((columns or column >= 0) and self._is_1553_log(log_file)):
            col_list = columns if columns else ([column] if column >= 0 else [0])
            col_map = getattr(self, "_1553_col_map", None)
            if not col_map:
                self._get_1553_columns(log_file)
                col_map = getattr(self, "_1553_col_map", {})
            units = []
            for c in col_list:
                cdef = col_map.get(c, {})
                u = cdef.get("unit", "hex")
                if u and u not in units:
                    units.append(u)
            return {"x_unit": "Timestamp", "y_unit": ", ".join(units) if units else "hex"}

        # COM log mode: determine units from column encoding
        if fmt == "com" or self._is_com_log(log_file):
            col_list = columns if columns else ([column] if column >= 0 else [0])
            units = []
            for c in col_list:
                _, u = self._com_col_info(c)
                if u and u not in units:
                    units.append(u)
            return {"x_unit": "Timestamp", "y_unit": ", ".join(units)}

        # Multi-column mode: extract units from column headers
        if columns or column >= 0:
            col_list = columns if columns else [column]
            header_idx, headers, _sep = self._find_header_row(log_file)
            if headers:
                # For y_unit, join all unique units
                units = []
                for c in col_list:
                    if 0 <= c < len(headers):
                        m = re.match(r'.*<(.+?)>\s*\((.+?)\)', headers[c])
                        if m:
                            units.append(m.group(2).strip())
                unique_units = list(dict.fromkeys(units))  # preserve order, dedup
                y_unit = ", ".join(unique_units) if unique_units else ""
                return {"x_unit": "Timestamp", "y_unit": y_unit}
            return {"x_unit": "Timestamp", "y_unit": ""}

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
                        xu = matches[0][1]
                        if xu.lower() in ("ms", "s", "seg", "us", "min"):
                            xu = "Timestamp"
                        return {"x_unit": xu, "y_unit": matches[1][1]}
        except Exception:
            pass
        return {"x_unit": "", "y_unit": ""}

    @Slot(result=str)
    def logsDirectory(self):
        return self._logs_dir.replace("\\", "/")

    @Slot(result="QVariantList")
    def getAvailableLogFiles(self):
        """Scan the logs directory for CSV/log/txt files.
        Returns list of {name, path} for all files found."""
        result = []
        exts = (".csv", ".log", ".txt", ".xls")
        # Collect log files already used by existing graphs
        used_files = set()
        for m in self._meta.values():
            lf = m.get("log_file", "")
            if lf:
                used_files.add(os.path.normpath(lf).lower())
        try:
            for f in sorted(os.listdir(self._logs_dir)):
                if f.startswith("."):
                    continue
                if any(f.lower().endswith(e) for e in exts):
                    full = os.path.join(self._logs_dir, f)
                    if os.path.isfile(full):
                        result.append({
                            "name": f,
                            "path": full.replace("\\", "/"),
                            "used": os.path.normpath(full).lower() in used_files
                        })
        except Exception:
            pass
        return result
