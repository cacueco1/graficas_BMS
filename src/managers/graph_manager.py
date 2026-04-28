# -*- coding: utf-8 -*-
"""
Graph Manager - Handles graph creation, persistence, and log file parsing.
Graphs are stored in settings.json and survive app restarts.
"""

import os
import json
import re
import uuid
import bisect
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
            sub = self._detect_com_subtype(log_file)
            if sub:
                meta["com_subtype"] = sub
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
            sub = self._detect_com_subtype(log_file)
            if sub:
                meta["com_subtype"] = sub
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
            sub = self._detect_com_subtype(log_file)
            if sub:
                meta["com_subtype"] = sub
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

    # ── Threshold persistence ──
    @Slot(str, str, result=str)
    def setGraphThresholds(self, graph_id: str, thresholds_json: str) -> str:
        """Save thresholds for a graph. thresholds_json is a JSON array of
        {y: float, color: str, label: str, style: 'warn'|'critical'}."""
        if graph_id not in self._meta:
            return "Graph not found"
        try:
            thresholds = json.loads(thresholds_json)
            self._meta[graph_id]["thresholds"] = thresholds
            self._save_meta()
            return ""
        except Exception as e:
            return str(e)

    @Slot(str, result=str)
    def getGraphThresholds(self, graph_id: str) -> str:
        """Get saved thresholds for a graph as JSON."""
        meta = self._meta.get(graph_id, {})
        t = meta.get("thresholds", [])
        return json.dumps(t)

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
            "com_subtype": meta.get("com_subtype", ""),
        }

    @Slot(str, result=float)
    def getGraphT0(self, graph_id: str):
        """Return t0 (base timestamp in total seconds) for a graph.
        Used to convert x-axis offsets back to original timestamps."""
        cache = getattr(self, "_1553_cache", None)
        if cache and cache.get("graph_id") == graph_id:
            return float(cache.get("t0", 0))
        return 0.0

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

    def _detect_com_subtype(self, filepath: str) -> str:
        """Detect COM log subtype: 'com14', 'com15', or '' (generic).
        COM14 = step-current data, COM15 = BMS monitoring data."""
        fname = os.path.basename(filepath).upper()
        if "COM14" in fname:
            return "com14"
        if "COM15" in fname:
            return "com15"
        # Fallback: scan content for BMS-specific patterns
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                for i, line in enumerate(f):
                    if i > 200:
                        break
                    if "Cell_Id;Voltage(mV);Current(mA)" in line:
                        return "com14"
                    if any(p in line for p in (
                        "C2C established successfully",
                        "P2C established successfully",
                        "RECALIBRATION",
                        "Update parameters",
                        "Obtained new Q",
                        "Write new Q on SRAM",
                    )):
                        return "com15"
        except Exception:
            pass
        return ""

    @Slot(str, result=str)
    def getComSubtype(self, filepath: str) -> str:
        """Public slot for QML to check COM log subtype."""
        return self._detect_com_subtype(filepath)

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
                    "t0": t0 or 0,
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
                "t0": t0 or 0,
                "error": ""
            }
        except Exception as e:
            return {"x": [], "y": [], "series": [], "t0": 0, "error": str(e)}

    # ── 1553 ICD Definitions (TDE BMS ICDs) ──

    # Housekeeping fields (SA=03, RT→BC, 9 data words = 144 bits)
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

    # "Not Valid" patterns for error groups (per ICD: 0xFFF = Not Valid)
    # Also includes the 0x00FF init pattern observed when BMS is in Power ON
    _BAT_ERRORS_NOT_VALID = (0x0FFF, 0x00FF, 0xFFFF)
    _BMS_ERRORS_NOT_VALID = (0x0FFF, 0xFFFF)
    # Full 16-bit error field offsets for group-level checks
    _BAT_ERRORS_FIELD = {"offset": 8, "length": 16}
    _BMS_ERRORS_FIELD = {"offset": 32, "length": 16}

    _ICD_HK_FIELDS = [
        {"name": "Battery Status",      "offset": 0,  "length": 2,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
         "enum": {0: "Nominal", 1: "Degraded", 2: "Alarm", 3: "Not Valid"}},
        {"name": "Battery Domain",      "offset": 2,  "length": 2,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
         "enum": {0: "Charge", 1: "Discharge", 2: "Standby", 3: "Not Valid"}},
        # Battery Errors — expanded to individual 1-bit flags (error_group for Not Valid check)
        {"name": "Err: Sngl Cell Over-Charge",    "offset": 8,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bat"},
        {"name": "Err: Multi Cell Over-Charge",    "offset": 9,  "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bat"},
        {"name": "Err: Sngl Cell Over-Discharge",  "offset": 10, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bat"},
        {"name": "Err: Multi Cell Over-Discharge",  "offset": 11, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bat"},
        {"name": "Err: Sngl Cell Over-Temp",       "offset": 12, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bat"},
        {"name": "Err: Multi Cell Over-Temp",       "offset": 13, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bat"},
        {"name": "Err: Cell Temp Critical",         "offset": 14, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bat"},
        {"name": "Err: Battery Over-Charge",        "offset": 15, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bat"},
        {"name": "Err: Battery Over-Discharge",     "offset": 16, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bat"},
        {"name": "Err: Sngl String Over-Current",   "offset": 17, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bat"},
        {"name": "Err: Multi String Over-Current",   "offset": 18, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bat"},
        {"name": "BMS Status",          "offset": 24, "length": 3,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
         "enum": {0: "Power ON", 1: "Standby", 2: "Operational", 3: "Maintenance", 4: "Self-Test", 5: "Safe", 6: "Not Used", 7: "Not Valid"}},
        {"name": "Balance Status",      "offset": 27, "length": 2,  "scale": 1.0, "bias": 0, "unit": "",  "type": "enum",
         "enum": {0: "Inactive", 1: "Cell to Cell", 2: "Pack to Cell", 3: "Not Valid"}},
        # BMS Errors — expanded to individual 1-bit flags (error_group for Not Valid check)
        {"name": "Err: Balance System",              "offset": 32, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bms"},
        {"name": "Err: Battery Monitoring",           "offset": 33, "length": 1, "scale": 1.0, "bias": 0, "unit": "", "type": "flag", "error_group": "bms"},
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
                {"name": "Cell Temperature", "offset": 32, "length": 16, "scale": 1.0/0.65, "bias": -19500.0/0.65, "unit": "°C",  "type": "numeric"},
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

    # Multi-block Feedback: code 0x0013 response spans SA15-SA18
    # SA15: [code] + 31 data words; SA16-SA18: 32 data words each
    # Assembled payload = 127 words = 24 battery modules × 5 words + padding
    # ICD F19 (Get All Cell Info): per module = Voltage(16b) + Current(16b) + Temp(16b) + SoC(8b)+SOHC(8b) + SOHR(8b)+pad(8b)
    # Formulas from CoPilot bus analyzer:
    #   V = raw / 15              (mV per cell)
    #   C = (raw - 32760) / 9.1   (mA)
    #   T = (raw - 19500) / 0.65  (°C)
    #   SoC  = lo_byte / 2.5      (%)
    #   SOHC = hi_byte / 2.5      (%)  State-of-Health Cell
    #   SOHR = hi_byte / 2.5      (%)  State-of-Health Resistance
    _ICD_BAT_MODULE = {
        "code": 0x0013,
        "sas": (15, 16, 17, 18),
        "code_sa": 15,          # which SA carries the code word
        "n_modules": 24,
        "words_per_module": 5,
        "fields": [
            {"name": "Voltage",     "word": 0, "scale": 1 / 15,           "bias": 0,               "unit": "mV"},
            {"name": "Current",     "word": 1, "scale": 1 / 9.1,          "bias": -32760 / 9.1,    "unit": "mA"},
            {"name": "Temperature", "word": 2, "scale": 1.0 / 0.65,       "bias": -19500.0 / 0.65, "unit": "°C"},
            {"name": "SoC",         "word": 3, "byte": "lo", "scale": 1 / 2.5, "bias": 0,          "unit": "%"},
            {"name": "SOHC",        "word": 3, "byte": "hi", "scale": 1 / 2.5, "bias": 0,          "unit": "%"},
            {"name": "SOHR",        "word": 4, "byte": "hi", "scale": 1 / 2.5, "bias": 0,          "unit": "%"},
        ],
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

    def _is_error_group_not_valid(self, words, group):
        """Check if an error flag group is in a 'Not Valid' / init state.
        group: 'bat' for Battery Errors (offset 8, 16b) or 'bms' for BMS Errors (offset 32, 16b).
        Returns True if the full 16-bit error field matches a Not Valid pattern."""
        if group == "bat":
            fld = self._BAT_ERRORS_FIELD
            patterns = self._BAT_ERRORS_NOT_VALID
        elif group == "bms":
            fld = self._BMS_ERRORS_FIELD
            patterns = self._BMS_ERRORS_NOT_VALID
        else:
            return False
        raw16 = self._extract_1553_bits(words, fld["offset"], fld["length"])
        return raw16 in patterns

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
        """Check if a file is a CoPilot 1553 Bus Monitor export (text or RAW)."""
        return self._is_1553_text_log(filepath) or self._is_1553_raw(filepath)

    def _is_1553_text_log(self, filepath: str) -> bool:
        """Check if a file is a CoPilot formatted text log."""
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                first_line = f.readline().strip()
                return first_line.startswith("CoPilot -- Formatted Monitor Record Export")
        except Exception:
            return False

    def _is_1553_raw(self, filepath: str) -> bool:
        """Check if a file is a CoPilot 1553 RAW hex export."""
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                first_line = f.readline().strip()
                return first_line.startswith("Version\tDataType\tRecordVersion")
        except Exception:
            return False

    @staticmethod
    def _raw_cwd1_decode(cwd1_val):
        """Decode a 1553 command word value into {rt, tr, sa, wc}."""
        rt = (cwd1_val >> 11) & 0x1F
        tr_bit = (cwd1_val >> 10) & 0x1
        sa = (cwd1_val >> 5) & 0x1F
        wc = cwd1_val & 0x1F
        if wc == 0:
            wc = 32
        return {"rt": rt, "tr": "T" if tr_bit == 1 else "R", "sa": sa, "wc": wc}

    @staticmethod
    def _format_raw_time(time_us):
        """Format microseconds as DDD:HH:MM:SS,uuuuuu string."""
        total_s = time_us / 1_000_000
        days = int(total_s // 86400)
        rem = total_s % 86400
        hours = int(rem // 3600)
        rem %= 3600
        mins = int(rem // 60)
        secs = int(rem % 60)
        micro = int(time_us % 1_000_000)
        return f"{days:03d}:{hours:02d}:{mins:02d}:{secs:02d},{micro:06d}"

    def _scan_1553_msg_types(self, filepath: str):
        """Scan a 1553 log to discover message types and their CW patterns.
        Returns list of {sa, tr, msg_name, cw_str, count, sample_words}."""
        if self._is_1553_raw(filepath):
            return self._scan_1553_raw_msg_types(filepath)
        types = {}
        current_cw = None
        current_msg = ""
        # Track known ICD codes on FB/CMD SAs for better sample selection
        fb_code_samples = {}
        known_fb_codes = set(self._ICD_FB_FIELDS.keys()) | {self._ICD_BAT_MODULE["code"]}
        known_cmd_codes = set(self._ICD_CMD_FIELDS.keys())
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
                        words = [int(w, 16) for w in stripped.split() if w.startswith("0x")]
                        if key not in types:
                            types[key] = {
                                "sa": current_cw["sa"], "tr": current_cw["tr"],
                                "wc": current_cw["wc"], "msg_name": current_msg,
                                "count": 0, "sample_words": words,
                            }
                        types[key]["count"] += 1

                        # Track known ICD codes for FB/CMD SAs
                        sa_info = self._ICD_SA_MAP.get(key)
                        if sa_info and sa_info["type"] in ("fb", "cmd") and words:
                            w0 = words[0]
                            relevant = known_fb_codes if sa_info["type"] == "fb" else known_cmd_codes
                            if w0 in relevant:
                                if key not in fb_code_samples:
                                    fb_code_samples[key] = {}
                                if w0 not in fb_code_samples[key]:
                                    fb_code_samples[key][w0] = words

                        current_cw = None
                        current_msg = ""
        except Exception:
            pass

        # Expand FB/CMD entries with known ICD codes
        result = []
        for entry in types.values():
            key = (entry["sa"], entry["tr"])
            code_map = fb_code_samples.get(key)
            if code_map:
                first = True
                for code, sample in code_map.items():
                    if first:
                        entry["sample_words"] = sample
                        result.append(entry)
                        first = False
                    else:
                        result.append({**entry, "sample_words": sample})
                if first:
                    result.append(entry)
            else:
                result.append(entry)
        return result

    def _scan_1553_raw_msg_types(self, filepath: str):
        """Scan a RAW 1553 file to discover message types."""
        types = {}
        # For FB SAs, track all unique first-word codes with their sample
        fb_code_samples = {}  # (sa, tr) -> {code: sample_words}
        known_fb_codes = set(self._ICD_FB_FIELDS.keys()) | {self._ICD_BAT_MODULE["code"]}
        known_cmd_codes = set(self._ICD_CMD_FIELDS.keys())
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                f.readline()  # file header names
                f.readline()  # file header values
                f.readline()  # record header names
                for line in f:
                    cols = line.strip().split("\t")
                    if len(cols) < 12:
                        continue
                    cwd1_val = int(cols[7], 16)
                    cw = self._raw_cwd1_decode(cwd1_val)
                    dc = int(cols[5], 16)
                    key = (cw["sa"], cw["tr"])
                    if key not in types:
                        words = [int(cols[12 + j], 16) for j in range(min(dc, 32)) if 12 + j < len(cols)]
                        sa_info = self._ICD_SA_MAP.get(key)
                        msg_name = sa_info["name"] if sa_info else f"SA{cw['sa']} {'RT→BC' if cw['tr'] == 'T' else 'BC→RT'}"
                        types[key] = {
                            "sa": cw["sa"], "tr": cw["tr"],
                            "wc": cw["wc"], "msg_name": msg_name,
                            "count": 0, "sample_words": words,
                        }
                    types[key]["count"] += 1

                    # For FB/CMD SAs, track known ICD codes with their sample
                    sa_info = self._ICD_SA_MAP.get(key)
                    if sa_info and sa_info["type"] in ("fb", "cmd"):
                        if dc > 0 and len(cols) > 12:
                            w0 = int(cols[12], 16)
                            relevant = known_fb_codes if sa_info["type"] == "fb" else known_cmd_codes
                            if w0 in relevant:
                                if key not in fb_code_samples:
                                    fb_code_samples[key] = {}
                                if w0 not in fb_code_samples[key]:
                                    words = [int(cols[12 + j], 16) for j in range(min(dc, 32)) if 12 + j < len(cols)]
                                    fb_code_samples[key][w0] = words
        except Exception:
            pass

        # Expand FB/CMD entries: replace sample with ICD-matching code,
        # and create extra entries for additional known codes on same SA.
        result = []
        for entry in types.values():
            key = (entry["sa"], entry["tr"])
            code_map = fb_code_samples.get(key)
            if code_map:
                first = True
                for code, sample in code_map.items():
                    if first:
                        entry["sample_words"] = sample
                        result.append(entry)
                        first = False
                    else:
                        result.append({**entry, "sample_words": sample})
                if first:
                    result.append(entry)  # no ICD codes found, keep original
            else:
                result.append(entry)
        return result

    def _get_1553_columns(self, filepath: str):
        """Return selectable columns for a 1553 log using ICD decoding.
        Returns list of {index, name, unit, _icd_*} for QML column selector."""
        msg_types = self._scan_1553_msg_types(filepath)
        columns = []
        idx = 0
        _bat_module_done = False  # only emit battery module columns once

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
                        "_field_type": field["type"],
                    })
                    idx += 1

            elif sa_info and sa_info["type"] == "fb":
                # Check for multi-block battery module (code 0x0013)
                sample = mt.get("sample_words", [])
                bat = self._ICD_BAT_MODULE
                if (sa == bat["code_sa"] and sample
                        and sample[0] == bat["code"] and not _bat_module_done):
                    # Check all required SAs exist
                    sa_keys = {m["sa"] for m in msg_types if m["tr"] == "T"}
                    if all(s in sa_keys for s in bat["sas"]):
                        _bat_module_done = True
                        for bi in range(bat["n_modules"]):
                            for field in bat["fields"]:
                                columns.append({
                                    "index": idx,
                                    "name": f"[BAT:{bi+1:02d}] {field['name']}",
                                    "unit": field["unit"],
                                    "_icd_msg": "bat_module",
                                    "_bat_idx": bi,
                                    "_bat_field": field,
                                    "_field_type": "numeric",
                                })
                                idx += 1
                        # Skip individual FB columns for the multiblock SAs
                        continue

                # Feedback — decode using first data word as code
                # Skip SAs already handled by multiblock battery module
                if _bat_module_done and sa in self._ICD_BAT_MODULE["sas"]:
                    continue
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
                                "_field_type": field["type"],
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
                                "_field_type": field["type"],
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
                        "_field_type": "numeric",
                    })
                    idx += 1

        # Cache the column map for use in _load_1553_data
        self._1553_col_map = {c["index"]: c for c in columns}
        return columns

    @staticmethod
    def _bat_module_extract(payload, bat_idx, field_def):
        """Extract a single battery module field value from assembled payload."""
        bm = GraphManager._ICD_BAT_MODULE
        offset = bat_idx * bm["words_per_module"]
        wi = offset + field_def["word"]
        if wi >= len(payload):
            return float("nan")
        raw_word = payload[wi]
        byte_sel = field_def.get("byte")
        if byte_sel == "hi":
            raw = (raw_word >> 8) & 0xFF
        elif byte_sel == "lo":
            raw = raw_word & 0xFF
        else:
            raw = raw_word
        return raw * field_def["scale"] + field_def["bias"]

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
                cdef = {"_icd_msg": "raw", "_icd_sa": -1, "_icd_tr": "", "_icd_word": c, "name": f"Word {c}", "unit": "hex"}
            col_defs.append(cdef)

        if self._is_1553_raw(filepath):
            return self._load_1553_raw_data(filepath, columns, col_defs)

        # Parse the text log
        x_data = []
        series_data = [[] for _ in columns]
        t0 = None
        current_time = None
        current_sa = None
        current_tr = None

        # Battery module accumulation for text logs
        bat = self._ICD_BAT_MODULE
        has_bat_cols = any(c.get("_icd_msg") == "bat_module" for c in col_defs)
        bat_buf = {}
        bat_time = None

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

                        # ── Battery module accumulation (text log) ──
                        if (has_bat_cols and current_tr == "T"
                                and current_sa in bat["sas"]):
                            if (current_sa == bat["code_sa"]
                                    and words and words[0] == bat["code"]):
                                bat_buf = {current_sa: words}
                                bat_time = current_time
                            elif bat_buf:
                                bat_buf[current_sa] = words
                            if len(bat_buf) == len(bat["sas"]):
                                payload = bat_buf[bat["sas"][0]][1:]
                                for s in bat["sas"][1:]:
                                    payload.extend(bat_buf.get(s, []))
                                bat_vals = [float("nan")] * len(columns)
                                bat_ok = False
                                for ci, cdef in enumerate(col_defs):
                                    if cdef.get("_icd_msg") != "bat_module":
                                        continue
                                    bi = cdef["_bat_idx"]
                                    fd = cdef["_bat_field"]
                                    bat_vals[ci] = self._bat_module_extract(
                                        payload, bi, fd)
                                    bat_ok = True
                                if bat_ok:
                                    if t0 is None:
                                        t0 = bat_time
                                    x_data.append(bat_time - t0)
                                    for ci, v in enumerate(bat_vals):
                                        series_data[ci].append(v)
                                bat_buf = {}
                            current_time = None
                            current_sa = None
                            current_tr = None
                            continue

                        has_data = False
                        values = [float("nan")] * len(columns)
                        for ci, cdef in enumerate(col_defs):
                            msg_type = cdef.get("_icd_msg", "raw")
                            target_sa = cdef.get("_icd_sa", -1)
                            target_tr = cdef.get("_icd_tr", "")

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

            series = []
            for ci, cdef in enumerate(col_defs):
                series.append({
                    "y": series_data[ci],
                    "name": cdef.get("name", f"Col {columns[ci]}"),
                    "unit": cdef.get("unit", ""),
                    "_field_type": cdef.get("_field_type", "numeric"),
                })

            return {
                "x": x_data,
                "y": series_data[0] if series_data else [],
                "series": series,
                "t0": t0 or 0,
                "error": ""
            }
        except Exception as e:
            return {"x": [], "y": [], "series": [], "t0": 0, "error": str(e)}

    def _load_1553_raw_data(self, filepath, columns, col_defs):
        """Parse a 1553 RAW hex file for time-series plotting.
        Uses cached records from analyze1553() when available to avoid
        re-parsing the entire file (critical for large RAW files)."""
        x_data = []
        series_data = [[] for _ in columns]
        t0 = None

        # Detect if any requested columns need multiblock battery assembly
        bat = self._ICD_BAT_MODULE
        has_bat_cols = any(c.get("_icd_msg") == "bat_module" for c in col_defs)
        bat_buf = {}       # sa -> words (accumulates one cycle)
        bat_time = None    # timestamp of first block in cycle

        try:
            # ── Choose record source ──
            cache = getattr(self, "_1553_cache", None)
            cached_records = cache.get("records") if cache else None

            if cached_records:
                # Fast path: iterate pre-parsed records from analyze1553()
                record_iter = (
                    (rec["time"], rec["cw"], rec.get("words_int", []))
                    for rec in cached_records
                    if rec.get("cw") is not None
                )
            else:
                # Slow path: parse file from scratch
                record_iter = self._iter_raw_file_records(filepath)

            for time_s, cw, words in record_iter:
                current_sa = cw["sa"]
                current_tr = cw["tr"]

                # ── Battery module accumulation ──
                if has_bat_cols and current_tr == "T" and current_sa in bat["sas"]:
                    if current_sa == bat["code_sa"] and words and words[0] == bat["code"]:
                        bat_buf = {current_sa: words}
                        bat_time = time_s
                    elif bat_buf:
                        bat_buf[current_sa] = words

                    # Check if cycle is complete (all SAs received)
                    if len(bat_buf) == len(bat["sas"]):
                        payload = bat_buf[bat["sas"][0]][1:]  # skip code word
                        for s in bat["sas"][1:]:
                            payload.extend(bat_buf.get(s, []))
                        # Extract battery values
                        bat_values = [float("nan")] * len(columns)
                        bat_has_data = False
                        for ci, cdef in enumerate(col_defs):
                            if cdef.get("_icd_msg") != "bat_module":
                                continue
                            bi = cdef["_bat_idx"]
                            fd = cdef["_bat_field"]
                            bat_values[ci] = self._bat_module_extract(payload, bi, fd)
                            bat_has_data = True
                        if bat_has_data:
                            if t0 is None:
                                t0 = bat_time
                            x_data.append(bat_time - t0)
                            for ci, v in enumerate(bat_values):
                                series_data[ci].append(v)
                        bat_buf = {}
                    continue  # don't double-process FB records

                # ── Per-message column extraction ──
                has_data = False
                values = [float("nan")] * len(columns)
                for ci, cdef in enumerate(col_defs):
                    msg_type = cdef.get("_icd_msg", "raw")
                    target_sa = cdef.get("_icd_sa", -1)
                    target_tr = cdef.get("_icd_tr", "")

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
                                    data_words = words[1:]
                                    values[ci] = self._decode_1553_field(data_words, fb_def["fields"][fi])
                                    has_data = True
                    elif msg_type == "cmd":
                        code = cdef.get("_icd_code", -1)
                        if words and words[0] == code:
                            cmd_def = self._ICD_CMD_FIELDS.get(code)
                            if cmd_def:
                                fi = cdef.get("_icd_field_idx", 0)
                                if fi < len(cmd_def["fields"]):
                                    data_words = words[1:]
                                    values[ci] = self._decode_1553_field(data_words, cmd_def["fields"][fi])
                                    has_data = True
                    elif msg_type == "raw":
                        wi = cdef.get("_icd_word", 0)
                        if wi < len(words):
                            values[ci] = float(words[wi])
                            has_data = True

                if has_data:
                    if t0 is None:
                        t0 = time_s
                    x_data.append(time_s - t0)
                    for ci, v in enumerate(values):
                        series_data[ci].append(v)

            series = []
            for ci, cdef in enumerate(col_defs):
                series.append({
                    "y": series_data[ci],
                    "name": cdef.get("name", f"Col {columns[ci]}"),
                    "unit": cdef.get("unit", ""),
                    "_field_type": cdef.get("_field_type", "numeric"),
                })
            return {
                "x": x_data,
                "y": series_data[0] if series_data else [],
                "series": series,
                "t0": t0 or 0,
                "error": ""
            }
        except Exception as e:
            return {"x": [], "y": [], "series": [], "t0": 0, "error": str(e)}

    def _iter_raw_file_records(self, filepath):
        """Yield (time_s, cw, words_int) tuples from a RAW hex file."""
        with open(filepath, "r", encoding="utf-8") as f:
            f.readline()  # file header names
            f.readline()  # file header values
            f.readline()  # record header names
            for line in f:
                cols = line.strip().split("\t")
                if len(cols) < 12:
                    continue
                tt_low = int(cols[1], 16)
                tt_high = int(cols[2], 16)
                time_s = ((tt_high << 32) | tt_low) / 1_000_000
                cwd1_val = int(cols[7], 16)
                cw = self._raw_cwd1_decode(cwd1_val)
                dc = int(cols[5], 16)
                words = [int(cols[12 + j], 16) for j in range(min(dc, 32)) if 12 + j < len(cols)]
                yield time_s, cw, words

    def _parse_raw_1553_records(self, filepath):
        """Parse a CoPilot 1553 RAW hex file into records + raw_lines.
        Returns (records, raw_lines) matching the structure of text log parsing."""
        records = []
        raw_lines = []

        with open(filepath, "r", encoding="utf-8") as f:
            header_names = f.readline().rstrip()
            header_vals = f.readline().rstrip()
            rec_header = f.readline().rstrip()

            # First 3 lines are headers
            raw_lines.append(header_names)
            raw_lines.append(header_vals)
            raw_lines.append(rec_header)

            prev_time = None
            for line_no_offset, line in enumerate(f):
                raw = line.rstrip()
                file_line_no = line_no_offset + 3  # offset for 3 header lines
                raw_lines.append(raw)

                cols = raw.split("\t")
                if len(cols) < 12:
                    continue

                tt_low = int(cols[1], 16)
                tt_high = int(cols[2], 16)
                time_us = (tt_high << 32) | tt_low
                time_s = time_us / 1_000_000
                error_val = int(cols[3], 16)
                dc = int(cols[5], 16)
                cwd1_val = int(cols[7], 16)
                cw = self._raw_cwd1_decode(cwd1_val)

                # Data words
                n_words = min(dc, 32)
                words_int = []
                words_hex = []
                for j in range(n_words):
                    idx = 12 + j
                    if idx < len(cols):
                        val = int(cols[idx], 16)
                        words_int.append(val)
                        words_hex.append(f"0x{val:04X}")

                # Time formatting
                time_str = self._format_raw_time(time_us)
                dt = (time_s - prev_time) if prev_time is not None else 0
                dt_str = f"{dt:.6f}" if prev_time is not None else "0.000000"

                # Message name from SA map
                sa_info = self._ICD_SA_MAP.get((cw["sa"], cw["tr"]))
                msg_name = sa_info["name"] if sa_info else f"SA{cw['sa']} {'RT→BC' if cw['tr'] == 'T' else 'BC→RT'}"

                # Error detection: bit 0 = good message, higher bits = errors
                has_error = (error_val & 0xFFFE) != 0

                rec = {
                    "num": len(records),
                    "line_no": file_line_no,
                    "time": time_s,
                    "time_str": time_str,
                    "dt": dt,
                    "dt_str": dt_str,
                    "msg": msg_name,
                    "rt": f"RT:{cw['rt']:02d}",
                    "bus": "A",
                    "warn": "n/a",
                    "error": f"0x{error_val:04X}" if has_error else "n/a",
                    "cw": cw,
                    "words": words_hex,
                    "words_int": words_int,
                }
                records.append(rec)
                prev_time = time_s

        return records, raw_lines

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

        is_raw = self._is_1553_raw(log_file)

        if is_raw:
            # ── Parse RAW hex format ──
            try:
                records, raw_lines = self._parse_raw_1553_records(log_file)
            except Exception as e:
                return {"stats": {}, "changes": [], "total_records": 0, "error": str(e)}
        else:
            # ── Parse text log format ──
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
                    _nv_new = {g: self._is_error_group_not_valid(wi_new, g) for g in ("bat", "bms")}
                    _nv_old = {g: self._is_error_group_not_valid(wi_old, g) for g in ("bat", "bms")}
                    for field in self._ICD_HK_FIELDS:
                        old_raw = self._extract_1553_bits(wi_old, field["offset"], field["length"])
                        new_raw = self._extract_1553_bits(wi_new, field["offset"], field["length"])
                        if old_raw != new_raw:
                            eg = field.get("error_group")
                            if field["type"] == "enum":
                                enums = field.get("enum", {})
                                decoded_diffs.append({
                                    "field": field["name"],
                                    "old": enums.get(old_raw, str(old_raw)),
                                    "new": enums.get(new_raw, str(new_raw)),
                                })
                            elif field["type"] == "flag":
                                old_sup = bool(eg and _nv_old.get(eg))
                                new_sup = bool(eg and _nv_new.get(eg))
                                decoded_diffs.append({
                                    "field": field["name"],
                                    "old": "n/a" if old_sup else ("YES" if old_raw else "no"),
                                    "new": "n/a" if new_sup else ("YES" if new_raw else "no"),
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
        # Pre-build line→record mapping and line classification for raw log viewer
        rec_start_lines = set()
        hk_rec_lines = set()
        line_to_rec = {}   # line_no → record index
        for i, r in enumerate(records):
            ln = r.get("line_no")
            if ln is not None:
                rec_start_lines.add(ln)
                # Map all lines belonging to this record (until the next record starts)
                end_ln = records[i + 1]["line_no"] if i + 1 < len(records) else len(raw_lines)
                for l in range(ln, end_ln):
                    line_to_rec[l] = i
        for hi in hk_indices:
            ln = records[hi].get("line_no")
            if ln is not None:
                hk_rec_lines.add(ln)

        # Classify each raw line for syntax highlighting
        parsed_lines = []
        if is_raw:
            # RAW format: first 3 lines are headers, rest are 1:1 records
            for li, raw_text in enumerate(raw_lines):
                if li < 3:
                    parsed_lines.append({
                        "text": raw_text,
                        "type": "header",
                        "is_record_start": False,
                        "is_hk": False,
                        "rec_idx": -1,
                        "has_error": False,
                        "has_warn": False,
                        "msg_type": "",
                    })
                else:
                    rec_i = line_to_rec.get(li, -1)
                    has_error = False
                    has_warn = False
                    msg_type_key = ""
                    ltype = "data"
                    if rec_i >= 0:
                        rec = records[rec_i]
                        has_error = rec.get("error", "n/a") != "n/a"
                        has_warn = rec.get("warn", "n/a") != "n/a"
                        cw = rec.get("cw")
                        if cw:
                            sa_info = self._ICD_SA_MAP.get((cw["sa"], cw["tr"]))
                            msg_type_key = sa_info["type"] if sa_info else "other"
                            # Use message type for syntax coloring
                            if msg_type_key == "hk":
                                ltype = "record"
                            elif msg_type_key == "fb":
                                ltype = "data"
                            elif msg_type_key == "cmd":
                                ltype = "cw"
                    parsed_lines.append({
                        "text": raw_text,
                        "type": ltype,
                        "is_record_start": li in rec_start_lines,
                        "is_hk": li in hk_rec_lines,
                        "rec_idx": rec_i,
                        "has_error": has_error,
                        "has_warn": has_warn,
                        "msg_type": msg_type_key,
                    })
        else:
            # Text log format classification
            for li, raw_text in enumerate(raw_lines):
                stripped = raw_text.strip()
                if stripped.startswith("Record:"):
                    ltype = "record"
                elif stripped.startswith("T="):
                    ltype = "timestamp"
                elif stripped.startswith("dT="):
                    ltype = "delta"
                elif "Msg:" in stripped:
                    ltype = "msg"
                elif "Bus:" in stripped or "Warn:" in stripped:
                    ltype = "bus"
                elif stripped.startswith("| Cwd"):
                    ltype = "cw"
                elif stripped.startswith("0x"):
                    ltype = "data"
                elif stripped.startswith("CoPilot"):
                    ltype = "header"
                elif stripped == "" or stripped.startswith("---") or stripped.startswith("==="):
                    ltype = "separator"
                else:
                    ltype = "other"
                # Detect error/warning presence in this record
                rec_i = line_to_rec.get(li, -1)
                has_error = False
                has_warn = False
                msg_type_key = ""
                if rec_i >= 0:
                    rec = records[rec_i]
                    has_error = rec.get("error", "n/a") != "n/a"
                    has_warn = rec.get("warn", "n/a") != "n/a"
                    cw = rec.get("cw")
                    if cw:
                        sa_info = self._ICD_SA_MAP.get((cw["sa"], cw["tr"]))
                        msg_type_key = sa_info["type"] if sa_info else "other"
                parsed_lines.append({
                    "text": raw_text,
                    "type": ltype,
                    "is_record_start": li in rec_start_lines,
                    "is_hk": li in hk_rec_lines,
                    "rec_idx": rec_i,
                    "has_error": has_error,
                    "has_warn": has_warn,
                    "msg_type": msg_type_key,
                })

        # ── Build battery module cycle index ──
        # Each cycle = 4 consecutive records on SA 15,16,17,18 T with code 0x0013
        bat = self._ICD_BAT_MODULE
        bat_cycles = {}   # rec_index → assembled payload (for any rec in cycle)
        bat_cycle_list = []  # ordered list of {rec_idx, time, payload}
        bat_buf_idx = {}  # sa → record index (accumulator)
        for ri, r in enumerate(records):
            cw = r.get("cw")
            if not cw or cw["tr"] != "T" or cw["sa"] not in bat["sas"]:
                continue
            wi = r.get("words_int", [])
            if cw["sa"] == bat["code_sa"] and wi and wi[0] == bat["code"]:
                bat_buf_idx = {cw["sa"]: ri}
            elif bat_buf_idx:
                bat_buf_idx[cw["sa"]] = ri
            if len(bat_buf_idx) == len(bat["sas"]):
                # Assemble payload
                first_ri = bat_buf_idx[bat["sas"][0]]
                payload = records[first_ri].get("words_int", [])[1:]  # skip code
                cycle_rec_indices = [first_ri]
                for s in bat["sas"][1:]:
                    si = bat_buf_idx[s]
                    payload.extend(records[si].get("words_int", []))
                    cycle_rec_indices.append(si)
                # Map all records in this cycle to the payload
                for ci_ri in cycle_rec_indices:
                    bat_cycles[ci_ri] = payload
                bat_cycle_list.append({
                    "rec_idx": first_ri,
                    "time": records[first_ri].get("time", 0),
                    "payload": payload,
                })
                bat_buf_idx = {}

        # Pre-build sorted HK line numbers for binary search
        _hk_lines_sorted = []
        for ri in hk_indices:
            _hk_lines_sorted.append(records[ri].get("line_no", 0))

        # Restore persisted bookmarks for this log file
        log_file = self._meta.get(graph_id, {}).get("log_file", "")
        bm_key = "bookmarks_" + os.path.basename(log_file) if log_file else ""
        saved_bm = set()
        if bm_key:
            saved_bm = set(self._meta.get(graph_id, {}).get(bm_key, []))

        self._chart_data_cache = {}  # invalidate chart data cache
        self._1553_cache = {
            "graph_id": graph_id, "records": records, "t0": t0,
            "hk_indices": hk_indices, "raw_lines": raw_lines,
            "parsed_lines": parsed_lines,
            "rec_start_lines": rec_start_lines,
            "hk_rec_lines": hk_rec_lines,
            "line_to_rec": line_to_rec,
            "bat_cycles": bat_cycles,
            "bat_cycle_list": bat_cycle_list,
            "bookmarks": saved_bm,
            "_hk_lines_sorted": _hk_lines_sorted,
            "_decode_cache": {},  # line_no → decode result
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
        # Pre-compute Not Valid state for each error group once
        _nv_cache = {}
        for grp in ("bat", "bms"):
            _nv_cache[grp] = self._is_error_group_not_valid(wi, grp)

        for field in self._ICD_HK_FIELDS:
            raw = self._extract_1553_bits(wi, field["offset"], field["length"])
            decoded = self._decode_1553_field(wi, field)
            entry = {"name": field["name"], "raw": raw, "type": field["type"]}

            eg = field.get("error_group")
            suppressed = bool(eg and _nv_cache.get(eg))
            entry["suppressed"] = suppressed

            if field["type"] == "enum":
                entry["value"] = field.get("enum", {}).get(raw, f"Unknown({raw})")
            elif field["type"] == "flag":
                if suppressed:
                    entry["value"] = "n/a"
                else:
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
            if suppressed:
                tip_parts.append("⚠ Grupo de errores no válido (patrón de inicialización)")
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
        """Return a list of raw log lines with parsed metadata for syntax highlighting.
        Used for the raw log viewer."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return []
        parsed = cache.get("parsed_lines", [])
        total = len(parsed)
        start_line = max(0, min(start_line, total - 1))
        end = min(start_line + count, total)

        result = []
        for i in range(start_line, end):
            p = parsed[i]
            result.append({
                "line_no": i,
                "text": p["text"],
                "type": p["type"],
                "is_record_start": p["is_record_start"],
                "is_hk": p["is_hk"],
                "has_error": p["has_error"],
                "has_warn": p["has_warn"],
                "msg_type": p["msg_type"],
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
        """Dado un número de línea cruda, devuelve el índice HK más cercano anterior o igual.
        Uses binary search on pre-built sorted line list — O(log n)."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return -1
        hk_lines = cache.get("_hk_lines_sorted", [])
        if not hk_lines:
            return -1
        idx = bisect.bisect_right(hk_lines, line_no) - 1
        return idx if idx >= 0 else -1

    @Slot(str, int, result="QVariant")
    def decodeRecordAtLine(self, graph_id: str, line_no: int):
        """Decode the 1553 record that contains the given raw-log line.
        Returns {record_num, time_str, msg_type, msg_name, bus, warn, error,
                 cw: {rt,tr,sa,wc}, words_hex: [...],
                 decoded_fields: [{name, value, raw_hex, type, changed}]}
        or empty dict if no record found. Results are cached per line."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return {}
        # Check decode cache first
        dc = cache.get("_decode_cache", {})
        if line_no in dc:
            return dc[line_no]
        line_to_rec = cache.get("line_to_rec", {})
        rec_i = line_to_rec.get(line_no, -1)
        if rec_i < 0:
            return {}
        records = cache["records"]
        r = records[rec_i]
        t0 = cache["t0"]
        t = r.get("time", 0) - t0
        wi = r.get("words_int", [])
        cw = r.get("cw")

        result = {
            "record_num": r.get("num", 0),
            "time_str": self._format_seconds(t),
            "time_s": round(t, 3),
            "bus": r.get("bus", ""),
            "warn": r.get("warn", "n/a"),
            "error": r.get("error", "n/a"),
            "words_hex": [f"0x{w:04X}" for w in wi],
            "cw": None,
            "msg_type": "",
            "msg_name": "",
            "decoded_fields": [],
        }

        if not cw:
            return result
        result["cw"] = {"rt": cw["rt"], "tr": cw["tr"], "sa": cw["sa"], "wc": cw["wc"]}

        sa_info = self._ICD_SA_MAP.get((cw["sa"], cw["tr"]))
        if not sa_info:
            result["msg_type"] = "other"
            result["msg_name"] = f"SA{cw['sa']} {'Tx' if cw['tr']=='T' else 'Rx'}"
            return result

        msg_type = sa_info["type"]
        result["msg_type"] = msg_type
        result["msg_name"] = sa_info["name"]

        fields_def = []
        if msg_type == "hk":
            fields_def = self._ICD_HK_FIELDS
        elif msg_type == "fb" and wi:
            code = wi[0] & 0xFF
            # Check if this is a battery module multiblock record
            bat_cycles = cache.get("bat_cycles", {})
            if code == self._ICD_BAT_MODULE["code"] and rec_i in bat_cycles:
                payload = bat_cycles[rec_i]
                bm = self._ICD_BAT_MODULE
                sa_num = cw["sa"] - bm["sas"][0] + 1
                result["msg_name"] = f"All Cell Info ({sa_num}/4)"
                result["msg_type"] = "bat"
                # Decode all 24 modules
                bat_modules = []
                for mi in range(bm["n_modules"]):
                    module_fields = []
                    for fdef in bm["fields"]:
                        val = self._bat_module_extract(payload, mi, fdef)
                        if val != val:  # nan
                            module_fields.append({
                                "name": fdef["name"], "value": "---",
                                "unit": fdef.get("unit", ""), "raw_hex": "----",
                            })
                        else:
                            # Get raw word for hex display
                            offset = mi * bm["words_per_module"] + fdef["word"]
                            raw_w = payload[offset] if offset < len(payload) else 0
                            unit = fdef.get("unit", "")
                            module_fields.append({
                                "name": fdef["name"],
                                "value": f"{val:.1f} {unit}" if unit else f"{val:.1f}",
                                "unit": unit,
                                "raw_hex": f"0x{raw_w:04X}",
                            })
                    bat_modules.append({
                        "module": mi + 1,
                        "fields": module_fields,
                    })
                result["bat_modules"] = bat_modules
                return result
            fb = self._ICD_FB_FIELDS.get(code)
            if fb:
                result["msg_name"] = fb["name"]
                fields_def = fb["fields"]
                # For feedback, data starts at word 1
                wi = wi[1:] if len(wi) > 1 else []
        elif msg_type == "cmd" and wi:
            code = wi[0] & 0xFF
            cm = self._ICD_CMD_FIELDS.get(code)
            if cm:
                result["msg_name"] = cm["name"]
                fields_def = cm["fields"]
                wi = wi[1:] if len(wi) > 1 else []

        decoded = []
        for fld in fields_def:
            raw = self._extract_1553_bits(wi, fld["offset"], fld["length"])
            entry = {"name": fld["name"], "raw": raw, "type": fld["type"],
                     "raw_hex": f"0x{raw:02X}"}
            if fld["type"] == "enum":
                entry["value"] = fld.get("enum", {}).get(raw, f"Unknown({raw})")
            elif fld["type"] == "flag":
                entry["value"] = "YES" if raw else "no"
            elif fld["type"] == "numeric":
                val = self._decode_1553_field(wi, fld)
                entry["value"] = f"{val:.1f}" if val == val else "Not Valid"
                if fld.get("unit"):
                    entry["value"] += f" {fld['unit']}"
            else:
                entry["value"] = str(raw)
            decoded.append(entry)
        result["decoded_fields"] = decoded
        dc[line_no] = result
        return result

    @Slot(str, str, bool, result="QVariantList")
    def findRawLogLines(self, graph_id: str, query: str, use_regex: bool = False):
        """Search raw log lines for a text query (case-insensitive).
        When use_regex is True, query is treated as a regex pattern.
        Returns list of {line_no, text, match_start, match_end} for up to 500 matches."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return []
        parsed = cache.get("parsed_lines", [])
        results = []
        if use_regex:
            try:
                pattern = re.compile(query, re.IGNORECASE)
            except re.error:
                return []
            for i, p in enumerate(parsed):
                m = pattern.search(p["text"])
                if m:
                    results.append({"line_no": i, "text": p["text"].strip(),
                                    "match_start": m.start(), "match_end": m.end()})
                    if len(results) >= 500:
                        break
        else:
            q = query.lower()
            for i, p in enumerate(parsed):
                idx = p["text"].lower().find(q)
                if idx >= 0:
                    results.append({"line_no": i, "text": p["text"].strip(),
                                    "match_start": idx, "match_end": idx + len(q)})
                    if len(results) >= 500:
                        break
        return results

    # ── Phase 2: Bookmarks, Error Navigation, Filtering ──

    @Slot(str, int, result=bool)
    def toggleBookmark(self, graph_id: str, line_no: int) -> bool:
        """Toggle a bookmark on a raw-log line. Returns True if now bookmarked.
        Persists bookmarks to graph metadata."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            return False
        bm = cache.get("bookmarks", set())
        if line_no in bm:
            bm.discard(line_no)
            result = False
        else:
            bm.add(line_no)
            result = True
        # Persist to meta
        self._persist_bookmarks(graph_id)
        return result

    def _persist_bookmarks(self, graph_id: str):
        """Save current bookmarks to graph metadata for persistence."""
        cache = getattr(self, "_1553_cache", None)
        if not cache:
            return
        bm = cache.get("bookmarks", set())
        log_file = self._meta.get(graph_id, {}).get("log_file", "")
        if log_file and graph_id in self._meta:
            bm_key = "bookmarks_" + os.path.basename(log_file)
            self._meta[graph_id][bm_key] = sorted(bm)
            self._save_meta()

    @Slot(str, int, result=bool)
    def isBookmarked(self, graph_id: str, line_no: int) -> bool:
        """Check if a line is bookmarked."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            return False
        return line_no in cache.get("bookmarks", set())

    @Slot(str, result="QVariantList")
    def getBookmarks(self, graph_id: str):
        """Return sorted list of bookmarked line numbers."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            return []
        return sorted(cache.get("bookmarks", set()))

    @Slot(str, int, bool, result=int)
    def nextBookmark(self, graph_id: str, current_line: int, forward: bool) -> int:
        """Find next (or previous) bookmark from current_line. Returns -1 if none."""
        bm = self.getBookmarks(graph_id)
        if not bm:
            return -1
        if forward:
            for ln in bm:
                if ln > current_line:
                    return ln
            return bm[0]  # wrap around
        else:
            for ln in reversed(bm):
                if ln < current_line:
                    return ln
            return bm[-1]  # wrap around

    @Slot(str, int, bool, result=int)
    def nextErrorLine(self, graph_id: str, current_line: int, forward: bool) -> int:
        """Find next (or previous) record-start line that has an error.
        Returns the line number or -1."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            return -1
        parsed = cache.get("parsed_lines", [])
        total = len(parsed)
        if total == 0:
            return -1
        if forward:
            for i in range(current_line + 1, total):
                p = parsed[i]
                if p["is_record_start"] and p["has_error"]:
                    return i
            for i in range(0, current_line):
                p = parsed[i]
                if p["is_record_start"] and p["has_error"]:
                    return i
        else:
            for i in range(current_line - 1, -1, -1):
                p = parsed[i]
                if p["is_record_start"] and p["has_error"]:
                    return i
            for i in range(total - 1, current_line, -1):
                p = parsed[i]
                if p["is_record_start"] and p["has_error"]:
                    return i
        return -1

    @Slot(str, int, bool, result=int)
    def nextWarnLine(self, graph_id: str, current_line: int, forward: bool) -> int:
        """Find next (or previous) record-start line that has a warning.
        Returns the line number or -1."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            return -1
        parsed = cache.get("parsed_lines", [])
        total = len(parsed)
        if total == 0:
            return -1
        if forward:
            for i in range(current_line + 1, total):
                p = parsed[i]
                if p["is_record_start"] and p["has_warn"]:
                    return i
            for i in range(0, current_line):
                p = parsed[i]
                if p["is_record_start"] and p["has_warn"]:
                    return i
        else:
            for i in range(current_line - 1, -1, -1):
                p = parsed[i]
                if p["is_record_start"] and p["has_warn"]:
                    return i
            for i in range(total - 1, current_line, -1):
                p = parsed[i]
                if p["is_record_start"] and p["has_warn"]:
                    return i
        return -1

    @Slot(str, result="QVariant")
    def getRawLogStats(self, graph_id: str):
        """Return counts of records by message type, errors, warnings."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            return {}
        parsed = cache.get("parsed_lines", [])
        counts = {"hk": 0, "cmd": 0, "fb": 0, "sync": 0, "other": 0,
                  "errors": 0, "warnings": 0}
        for p in parsed:
            if p["is_record_start"]:
                mt = p["msg_type"]
                if mt in counts:
                    counts[mt] += 1
                elif mt:
                    counts["other"] += 1
                if p["has_error"]:
                    counts["errors"] += 1
                if p["has_warn"]:
                    counts["warnings"] += 1
        return counts

    def _get_filtered_indices(self, graph_id: str, filter_json: str):
        """Get or build cached list of line indices that pass the filter."""
        import json as _json
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            return []
        fc = cache.get("_filtered_cache")
        if fc and fc.get("filter_json") == filter_json:
            return fc["indices"]
        parsed = cache.get("parsed_lines", [])
        try:
            filters = _json.loads(filter_json)
        except Exception:
            filters = {}
        indices = []
        for i, p in enumerate(parsed):
            if not p["is_record_start"] and p["rec_idx"] < 0:
                indices.append(i)
                continue
            mt = p["msg_type"]
            if not mt or filters.get(mt, True):
                indices.append(i)
        cache["_filtered_cache"] = {"filter_json": filter_json, "indices": indices}
        return indices

    @Slot(str, str, int, int, result="QVariantList")
    def getFilteredRawLogPage(self, graph_id: str, filter_json: str,
                              start_idx: int, count: int):
        """Return raw log lines filtered by message type.
        filter_json: JSON object like '{"hk":true,"cmd":true,"fb":false,...}'
        Returns list of line entries matching the filter, paginated.
        Each entry includes original line_no for positioning."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            return []
        parsed = cache.get("parsed_lines", [])
        filtered = self._get_filtered_indices(graph_id, filter_json)
        if not filtered:
            return []

        # Paginate
        start_idx = max(0, min(start_idx, len(filtered) - 1))
        end = min(start_idx + count, len(filtered))
        result = []
        for j in range(start_idx, end):
            i = filtered[j]
            p = parsed[i]
            result.append({
                "line_no": i,
                "filtered_idx": j,
                "text": p["text"],
                "type": p["type"],
                "is_record_start": p["is_record_start"],
                "is_hk": p["is_hk"],
                "has_error": p["has_error"],
                "has_warn": p["has_warn"],
                "msg_type": p["msg_type"],
            })
        return result

    @Slot(str, str, result=int)
    def getFilteredRawLogTotal(self, graph_id: str, filter_json: str) -> int:
        """Return total number of lines after filtering by message type."""
        return len(self._get_filtered_indices(graph_id, filter_json))

    @Slot(str, str, int, result=int)
    def getFilteredIndexOf(self, graph_id: str, filter_json: str,
                           real_line_no: int) -> int:
        """Return the filtered index for a given real line number, or nearest."""
        indices = self._get_filtered_indices(graph_id, filter_json)
        if not indices:
            return -1
        idx = bisect.bisect_left(indices, real_line_no)
        if idx < len(indices) and indices[idx] == real_line_no:
            return idx
        # Return nearest visible index
        if idx < len(indices):
            return idx
        return len(indices) - 1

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

        # Pre-compute Not Valid state for error groups
        _nv_cache = {grp: self._is_error_group_not_valid(wi, grp) for grp in ("bat", "bms")}

        fields_info = []
        for fi, field in enumerate(self._ICD_HK_FIELDS):
            off = field["offset"]
            length = field["length"]
            color = self._FIELD_COLORS[fi % len(self._FIELD_COLORS)]
            eg = field.get("error_group")
            suppressed = bool(eg and _nv_cache.get(eg))
            # Decode the field value
            raw = self._extract_1553_bits(wi, off, length)
            if field["type"] == "enum":
                decoded = field.get("enum", {}).get(raw, f"Unknown({raw})")
            elif field["type"] == "flag":
                decoded = "n/a" if suppressed else ("YES" if raw else "no")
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
                "suppressed": suppressed,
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
                    "suppressed": fields_info[fi]["suppressed"] if fi >= 0 else False,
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

    # ── Battery Module Telemetry APIs ──

    def _decode_bat_cycle(self, payload):
        """Decode all 24 modules from a battery payload. Returns list of module dicts."""
        bm = self._ICD_BAT_MODULE
        modules = []
        for mi in range(bm["n_modules"]):
            mod = {"module": mi + 1}
            fields = []
            for fdef in bm["fields"]:
                val = self._bat_module_extract(payload, mi, fdef)
                offset = mi * bm["words_per_module"] + fdef["word"]
                raw_w = payload[offset] if offset < len(payload) else 0
                unit = fdef.get("unit", "")
                fields.append({
                    "name": fdef["name"],
                    "value": f"{val:.1f} {unit}" if unit else f"{val:.1f}",
                    "numeric": round(val, 2) if val == val else 0,
                    "unit": unit,
                    "raw_hex": f"0x{raw_w:04X}",
                })
            mod["fields"] = fields
            modules.append(mod)
        return modules

    def _bat_aggregate(self, modules):
        """Compute aggregate stats from decoded battery modules."""
        voltages = [f["numeric"] for m in modules for f in m["fields"] if f["name"] == "Voltage"]
        currents = [f["numeric"] for m in modules for f in m["fields"] if f["name"] == "Current"]
        temps = [f["numeric"] for m in modules for f in m["fields"] if f["name"] == "Temperature"]
        socs = [f["numeric"] for m in modules for f in m["fields"] if f["name"] == "SoC"]
        sohcs = [f["numeric"] for m in modules for f in m["fields"] if f["name"] == "SOHC"]
        sohrs = [f["numeric"] for m in modules for f in m["fields"] if f["name"] == "SOHR"]
        return {
            "v_min": round(min(voltages), 1) if voltages else 0,
            "v_max": round(max(voltages), 1) if voltages else 0,
            "v_avg": round(sum(voltages) / len(voltages), 1) if voltages else 0,
            "v_spread": round(max(voltages) - min(voltages), 1) if voltages else 0,
            "i_total": round(sum(currents), 1) if currents else 0,
            "t_max": round(max(temps), 1) if temps else 0,
            "t_min": round(min(temps), 1) if temps else 0,
            "t_avg": round(sum(temps) / len(temps), 1) if temps else 0,
            "soc_min": round(min(socs), 1) if socs else 0,
            "soc_max": round(max(socs), 1) if socs else 0,
            "soc_avg": round(sum(socs) / len(socs), 1) if socs else 0,
            "sohc_min": round(min(sohcs), 1) if sohcs else 0,
            "sohr_min": round(min(sohrs), 1) if sohrs else 0,
        }

    @Slot(str, int, result="QVariant")
    def getBatSnapshot(self, graph_id: str, hk_index: int):
        """Return the battery module snapshot closest to the given HK index.
        Returns {modules: [...], agg: {...}, cycle_index, time_str, time_s}."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return {"modules": [], "agg": {}, "cycle_index": -1}

        bat_list = cache.get("bat_cycle_list", [])
        if not bat_list:
            return {"modules": [], "agg": {}, "cycle_index": -1}

        hk_indices = cache.get("hk_indices", [])
        records = cache["records"]
        t0 = cache["t0"]

        # Find the HK record time
        if hk_indices and 0 <= hk_index < len(hk_indices):
            hk_time = records[hk_indices[hk_index]].get("time", 0)
        else:
            hk_time = bat_list[-1]["time"]

        # Binary search for closest battery cycle
        best_ci = 0
        best_dt = abs(bat_list[0]["time"] - hk_time)
        lo, hi = 0, len(bat_list) - 1
        while lo <= hi:
            mid = (lo + hi) // 2
            dt = bat_list[mid]["time"] - hk_time
            if abs(dt) < best_dt:
                best_dt = abs(dt)
                best_ci = mid
            if dt < 0:
                lo = mid + 1
            elif dt > 0:
                hi = mid - 1
            else:
                break

        cycle = bat_list[best_ci]
        modules = self._decode_bat_cycle(cycle["payload"])
        agg = self._bat_aggregate(modules)
        t = cycle["time"] - t0

        return {
            "modules": modules,
            "agg": agg,
            "cycle_index": best_ci,
            "total_cycles": len(bat_list),
            "time_str": self._format_seconds(t),
            "time_s": round(t, 3),
        }

    @Slot(str, int, result="QVariant")
    def getBatTimeSeries(self, graph_id: str, max_points: int = 200):
        """Return downsampled aggregate time-series for battery modules.
        Returns {times: [float], v_min: [...], v_max: [...], v_avg: [...],
                 i_total: [...], t_max: [...], soc_min: [...], soc_avg: [...],
                 count: int, total_cycles: int}."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return {"times": [], "count": 0, "total_cycles": 0}

        # Check cache
        ts_cache = cache.get("bat_timeseries")
        if ts_cache and ts_cache.get("max_points") == max_points:
            return ts_cache["data"]

        bat_list = cache.get("bat_cycle_list", [])
        t0 = cache["t0"]
        n = len(bat_list)
        if n == 0:
            return {"times": [], "count": 0, "total_cycles": 0}

        # Downsample
        if n <= max_points:
            sample = list(range(n))
        else:
            step = n / max_points
            sample = [int(i * step) for i in range(max_points)]
            if sample[-1] != n - 1:
                sample.append(n - 1)

        bm = self._ICD_BAT_MODULE
        keys = ["v_min", "v_max", "v_avg", "v_spread", "i_total",
                "t_max", "t_min", "t_avg", "soc_min", "soc_avg", "sohc_min", "sohr_min"]
        result_data = {k: [] for k in keys}
        result_data["times"] = []

        for si in sample:
            cycle = bat_list[si]
            modules = self._decode_bat_cycle(cycle["payload"])
            agg = self._bat_aggregate(modules)
            result_data["times"].append(round(cycle["time"] - t0, 3))
            for k in keys:
                result_data[k].append(agg.get(k, 0))

        result_data["count"] = len(sample)
        result_data["total_cycles"] = n
        cache["bat_timeseries"] = {"max_points": max_points, "data": result_data}
        return result_data

    @Slot(str, str, int, result="QVariant")
    def getBatHeatmapData(self, graph_id: str, field_name: str, max_cols: int = 150):
        """Return heatmap matrix: value[module][time] for a given field.
        field_name: 'Voltage', 'Current', 'Temperature', 'SoC', 'SOHC', 'SOHR'
        Returns {times: [...], modules: 24, data: [[v00,v01,...],[v10,...],...],
                 vmin, vmax, unit}."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return {"times": [], "modules": 0, "data": [], "vmin": 0, "vmax": 0, "unit": ""}

        bat_list = cache.get("bat_cycle_list", [])
        if not bat_list:
            return {"times": [], "modules": 0, "data": [], "vmin": 0, "vmax": 0, "unit": ""}

        t0 = cache["t0"]
        n = len(bat_list)
        bm = self._ICD_BAT_MODULE

        # Find field def for unit
        unit = ""
        for fdef in bm["fields"]:
            if fdef["name"] == field_name:
                unit = fdef.get("unit", "")
                break

        # Downsample time axis
        if n <= max_cols:
            sample = list(range(n))
        else:
            step = n / max_cols
            sample = [int(i * step) for i in range(max_cols)]
            if sample[-1] != n - 1:
                sample.append(n - 1)

        times = []
        # data[module_idx][time_idx]
        data = [[] for _ in range(bm["n_modules"])]
        vmin = float("inf")
        vmax = float("-inf")

        for si in sample:
            cycle = bat_list[si]
            times.append(round(cycle["time"] - t0, 3))
            modules = self._decode_bat_cycle(cycle["payload"])
            for mi, mod in enumerate(modules):
                val = 0
                for f in mod["fields"]:
                    if f["name"] == field_name:
                        val = f["numeric"]
                        break
                data[mi].append(round(val, 2))
                if val == val:  # not NaN
                    vmin = min(vmin, val)
                    vmax = max(vmax, val)

        if vmin == float("inf"):
            vmin = 0
            vmax = 1

        return {
            "times": times,
            "modules": bm["n_modules"],
            "data": data,
            "vmin": round(vmin, 2),
            "vmax": round(vmax, 2),
            "unit": unit,
        }

    @Slot(str, result="QVariant")
    def getBatStats(self, graph_id: str):
        """Return global battery statistics over the entire session.
        Returns {first: {...}, last: {...}, global: {...}, weakest_module: int}."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return {}

        bat_list = cache.get("bat_cycle_list", [])
        if not bat_list:
            return {}

        t0 = cache["t0"]
        first_mods = self._decode_bat_cycle(bat_list[0]["payload"])
        last_mods = self._decode_bat_cycle(bat_list[-1]["payload"])
        first_agg = self._bat_aggregate(first_mods)
        last_agg = self._bat_aggregate(last_mods)

        # Global min/max across all cycles (sample up to 50 evenly spaced)
        n = len(bat_list)
        sample_n = min(n, 50)
        step = max(1, n // sample_n)
        g_v_min, g_v_max = float("inf"), float("-inf")
        g_t_max = float("-inf")
        g_soc_min = float("inf")
        g_i_min, g_i_max = float("inf"), float("-inf")
        # Per-module SoC tracking to find weakest
        mod_soc_sum = [0.0] * self._ICD_BAT_MODULE["n_modules"]
        mod_count = 0

        for i in range(0, n, step):
            mods = self._decode_bat_cycle(bat_list[i]["payload"])
            agg = self._bat_aggregate(mods)
            g_v_min = min(g_v_min, agg["v_min"])
            g_v_max = max(g_v_max, agg["v_max"])
            g_t_max = max(g_t_max, agg["t_max"])
            g_soc_min = min(g_soc_min, agg["soc_min"])
            g_i_min = min(g_i_min, agg["i_total"])
            g_i_max = max(g_i_max, agg["i_total"])
            for mi, m in enumerate(mods):
                soc_val = next((f["numeric"] for f in m["fields"] if f["name"] == "SoC"), 0)
                mod_soc_sum[mi] += soc_val
            mod_count += 1

        # Weakest module = lowest average SoC
        mod_soc_avg = [s / mod_count if mod_count else 0 for s in mod_soc_sum]
        weakest = mod_soc_avg.index(min(mod_soc_avg)) + 1 if mod_soc_avg else 1

        return {
            "first": first_agg,
            "last": last_agg,
            "first_time": self._format_seconds(bat_list[0]["time"] - t0),
            "last_time": self._format_seconds(bat_list[-1]["time"] - t0),
            "global_v_min": round(g_v_min, 1),
            "global_v_max": round(g_v_max, 1),
            "global_t_max": round(g_t_max, 1),
            "global_soc_min": round(g_soc_min, 1),
            "global_i_min": round(g_i_min, 1),
            "global_i_max": round(g_i_max, 1),
            "v_drop": round(first_agg["v_avg"] - last_agg["v_avg"], 1),
            "soc_drop": round(first_agg["soc_avg"] - last_agg["soc_avg"], 1),
            "t_rise": round(last_agg["t_avg"] - first_agg["t_avg"], 1),
            "weakest_module": weakest,
            "total_cycles": n,
        }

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
                "t0": t0 or 0,
                "error": ""
            }
        except Exception as e:
            return {"x": [], "y": [], "series": [], "t0": 0, "error": str(e)}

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

    # ── 1553 Live Plot Support ──

    @Slot(str, result="QVariantList")
    def get1553Columns(self, graph_id: str):
        """Return selectable columns for the 1553 graph's log file.
        Strips internal fields that cause QVariant serialization issues."""
        meta = self._meta.get(graph_id, {})
        log_file = meta.get("log_file", "")
        if not log_file or not os.path.exists(log_file):
            return []
        raw_cols = self._get_1553_columns(log_file)
        # Strip internal Python-only fields for QML serialization
        result = []
        for c in raw_cols:
            entry = {
                "index": c["index"],
                "name": c["name"],
                "unit": c.get("unit", ""),
                "_icd_msg": c.get("_icd_msg", "raw"),
                "_field_type": c.get("_field_type", "numeric"),
            }
            result.append(entry)
        return result

    @Slot(str, str)
    def set1553LiveColumns(self, graph_id: str, columns_json: str):
        """Create/update a virtual graph entry for 1553 live plot.
        columns_json is a JSON array of column indices, e.g. '[0, 6, 12]'."""
        meta = self._meta.get(graph_id, {})
        live_id = "_1553_live_" + graph_id
        cols = json.loads(columns_json)
        self._meta[live_id] = {
            "name": "1553 Live",
            "log_file": meta.get("log_file", ""),
            "format": "1553",
            "columns": cols,
            "virtual": True,
        }

    @Slot(str, result=str)
    def get1553LiveRange(self, graph_id: str):
        """Return JSON {xmin, xmax, ymin, ymax} of the live 1553 plot data."""
        live_id = "_1553_live_" + graph_id
        data = self.loadGraphData(live_id)
        x = data.get("x", [])
        series = data.get("series", [])
        y = data.get("y", [])
        if not x:
            return ""
        import numpy as np
        xa = np.array(x, dtype=float)
        all_y = []
        if series:
            for s in series:
                all_y.extend(s.get("y", []))
        elif y:
            all_y = y
        if not all_y:
            return ""
        ya = np.array(all_y, dtype=float)
        return json.dumps({
            "xmin": float(xa.min()), "xmax": float(xa.max()),
            "ymin": float(ya.min()), "ymax": float(ya.max()),
        })

    _CHART_COLORS = [
        "#06b6d4", "#f59e0b", "#10b981", "#ef4444", "#8b5cf6",
        "#ec4899", "#14b8a6", "#f97316", "#6366f1", "#84cc16",
        "#e879f9", "#22d3ee", "#facc15", "#4ade80", "#fb923c",
        "#a78bfa", "#f472b6", "#2dd4bf", "#fbbf24", "#818cf8",
        "#a3e635", "#c084fc", "#67e8f9", "#fde047",
    ]

    @staticmethod
    def _lttb_downsample(x: list, series: list, target: int) -> list:
        """Largest-Triangle-Three-Buckets downsampling.
        Uses the sum of Y values across all continuous series to pick the
        visually most representative point per bucket.
        Always keeps first and last points."""
        n = len(x)
        if n <= target:
            return list(range(n))
        # Combine all continuous Y arrays for importance scoring
        y_combined = [0.0] * n
        n_series = 0
        for s in series:
            if s.get("_field_type", "numeric") in ("enum", "flag"):
                continue
            sy = s.get("y", [])
            for i in range(min(n, len(sy))):
                v = sy[i]
                if v == v:  # not NaN
                    y_combined[i] += v
            n_series += 1
        if n_series > 1:
            inv = 1.0 / n_series
            for i in range(n):
                y_combined[i] *= inv

        indices = [0]
        bucket_size = (n - 2) / (target - 2)
        a = 0  # index of previously selected point

        for bkt in range(target - 2):
            # Next bucket boundaries
            b_start = int((bkt + 1) * bucket_size) + 1
            b_end = int((bkt + 2) * bucket_size) + 1
            if b_end > n - 1:
                b_end = n - 1

            # Average of next bucket (for the triangle)
            c_start = b_end
            c_end = int((bkt + 3) * bucket_size) + 1 if bkt + 3 <= target - 2 else n
            if c_end > n:
                c_end = n
            avg_x = 0.0
            avg_y = 0.0
            c_count = c_end - c_start
            if c_count > 0:
                for ci in range(c_start, c_end):
                    avg_x += x[ci]
                    avg_y += y_combined[ci]
                avg_x /= c_count
                avg_y /= c_count
            else:
                avg_x = x[-1]
                avg_y = y_combined[-1]

            # Find point in current bucket with largest triangle area
            best_area = -1.0
            best_idx = b_start
            ax = x[a]
            ay = y_combined[a]
            for bi in range(b_start, min(b_end, n)):
                area = abs((ax - avg_x) * (y_combined[bi] - ay)
                           - (ax - x[bi]) * (avg_y - ay))
                if area > best_area:
                    best_area = area
                    best_idx = bi

            indices.append(best_idx)
            a = best_idx

        indices.append(n - 1)
        return indices

    @Slot(str, str, float, int, result=str)
    def detect1553Anomalies(self, graph_id: str, columns_json: str,
                            sigma: float = 5.0, window: int = 200) -> str:
        """Detect anomalous ranges in 1553 data using global statistics.
        Only flags values that deviate significantly from the overall series
        behavior. Uses global mean/std instead of rolling window to avoid
        flagging normal transitions (charge/discharge cycles).
        Returns JSON: {ranges: [{start_x, end_x, series_name}]}"""
        meta = self._meta.get(graph_id, {})
        log_file = meta.get("log_file", "")
        if not log_file:
            return json.dumps({"ranges": []})
        cols = json.loads(columns_json)
        if not cols:
            return json.dumps({"ranges": []})
        cache_key = (log_file, tuple(cols))
        _cdc = getattr(self, "_chart_data_cache", {})
        data = _cdc.get(cache_key) or self._load_1553_data(log_file, cols)
        x = data.get("x", [])
        raw_series = data.get("series", [])
        if not x or not raw_series:
            return json.dumps({"ranges": []})

        all_ranges = []
        # Only process first series to avoid duplicate ranges from correlated
        # battery modules (all 24 modules show the same transitions)
        processed = 0
        for s in raw_series:
            if processed >= 1:
                break
            sy = s.get("y", [])
            ft = s.get("_field_type", "numeric")
            if ft in ("enum", "flag") or len(sy) < window:
                continue
            processed += 1
            name = s.get("name", "")
            n = min(len(x), len(sy))
            # Compute global mean & std (robust: use median approach via sorting)
            valid = [(i, sy[i]) for i in range(n) if sy[i] == sy[i]]
            if len(valid) < window:
                continue
            vals = [v for _, v in valid]
            vals_sorted = sorted(vals)
            q1 = vals_sorted[len(vals_sorted) // 4]
            q3 = vals_sorted[3 * len(vals_sorted) // 4]
            iqr = q3 - q1
            if iqr == 0:
                continue
            median = vals_sorted[len(vals_sorted) // 2]
            # Use IQR-based outlier detection (more robust than z-score)
            # Only flag extreme outliers: beyond Q1 - sigma*IQR or Q3 + sigma*IQR
            lower = q1 - sigma * iqr
            upper = q3 + sigma * iqr
            # Scan for anomalous ranges
            in_anomaly = False
            start_x = 0.0
            start_i = 0
            min_duration_pts = max(5, n // 500)  # minimum points to count
            for i in range(n):
                v = sy[i]
                if v != v:
                    continue
                is_anom = v < lower or v > upper
                if is_anom:
                    if not in_anomaly:
                        start_x = x[i]
                        start_i = i
                        in_anomaly = True
                else:
                    if in_anomaly:
                        # Only keep if the anomalous run is long enough
                        if (i - start_i) >= min_duration_pts:
                            all_ranges.append({
                                "start_x": start_x,
                                "end_x": x[max(0, i - 1)],
                                "series_name": name
                            })
                        in_anomaly = False
            if in_anomaly and (n - start_i) >= min_duration_pts:
                all_ranges.append({
                    "start_x": start_x,
                    "end_x": x[n - 1],
                    "series_name": name
                })
        return json.dumps({"ranges": all_ranges})

    @Slot(str, str, result=str)
    def detect1553Cycles(self, graph_id: str, columns_json: str) -> str:
        """Detect charge/discharge cycles in battery or continuous data.
        Uses smoothed trend-direction changes to find valleys (cycle boundaries).
        Returns JSON: {cycles: [{start_x, end_x, idx, duration, vmin, vmax, delta}],
                       name, unit}"""
        meta = self._meta.get(graph_id, {})
        log_file = meta.get("log_file", "")
        if not log_file:
            return json.dumps({"cycles": []})
        cols = json.loads(columns_json)
        if not cols:
            return json.dumps({"cycles": []})
        cache_key = (log_file, tuple(cols))
        _cdc = getattr(self, "_chart_data_cache", {})
        data = _cdc.get(cache_key) or self._load_1553_data(log_file, cols)
        x = data.get("x", [])
        raw_series = data.get("series", [])
        if not x or not raw_series:
            return json.dumps({"cycles": []})
        # Pick first continuous series
        series = None
        for s in raw_series:
            if s.get("_field_type", "numeric") not in ("enum", "flag"):
                series = s
                break
        if series is None and raw_series:
            series = raw_series[0]
        if series is None:
            return json.dumps({"cycles": []})
        sy = series.get("y", [])
        n = min(len(x), len(sy))
        if n < 20:
            return json.dumps({"cycles": []})

        # Heavy smoothing to eliminate noise
        win = max(3, n // 100)
        cum = [0.0] * (n + 1)
        for i in range(n):
            v = sy[i] if sy[i] == sy[i] else 0.0
            cum[i + 1] = cum[i] + v
        smooth = [0.0] * n
        for i in range(n):
            lo = max(0, i - win)
            hi = min(n, i + win + 1)
            smooth[i] = (cum[hi] - cum[lo]) / (hi - lo)

        data_range = max(smooth) - min(smooth)
        if data_range == 0:
            return json.dumps({"cycles": []})

        # Compute trend direction using a coarser derivative
        # Compare smoothed value with value `step` samples back
        step = max(3, n // 200)
        trend = [0] * n  # +1=rising, -1=falling, 0=flat
        noise_band = data_range * 0.02  # 2% dead-band
        for i in range(step, n):
            diff = smooth[i] - smooth[i - step]
            if diff > noise_band:
                trend[i] = 1
            elif diff < -noise_band:
                trend[i] = -1

        # Find valleys: where trend goes from falling (-1) to rising (+1)
        # Also find peaks: where trend goes from rising (+1) to falling (-1)
        valleys = []
        min_cycle_pts = max(20, n // 50)  # minimum points in a cycle

        last_trend = 0
        for i in range(n):
            if trend[i] == 0:
                continue
            if last_trend == -1 and trend[i] == 1:
                # Transition from falling to rising = valley
                # Find the actual minimum in the transition zone
                zone_start = max(0, i - step * 3)
                zone_end = min(n, i + step)
                min_val = smooth[zone_start]
                min_idx = zone_start
                for j in range(zone_start, zone_end):
                    if smooth[j] < min_val:
                        min_val = smooth[j]
                        min_idx = j
                # Deduplicate: skip if too close to last valley
                if not valleys or (min_idx - valleys[-1]) > min_cycle_pts:
                    valleys.append(min_idx)
                elif smooth[min_idx] < smooth[valleys[-1]]:
                    valleys[-1] = min_idx
            last_trend = trend[i]

        # Build cycles from valley to valley
        # Add boundaries at start/end if needed
        if valleys:
            if valleys[0] > min_cycle_pts:
                valleys = [0] + valleys
            if n - 1 - valleys[-1] > min_cycle_pts:
                valleys.append(n - 1)
        elif n > min_cycle_pts:
            # No valleys found = single monotonic segment, not a cycle
            return json.dumps({"cycles": [], "name": series.get("name", ""),
                               "unit": series.get("unit", "")})

        cycles = []
        for ci in range(len(valleys) - 1):
            i0 = valleys[ci]
            i1 = valleys[ci + 1]
            seg = sy[i0:i1 + 1]
            valid = [v for v in seg if v == v]
            if not valid:
                continue
            vmin_val = min(valid)
            vmax_val = max(valid)
            delta = vmax_val - vmin_val
            # Skip trivial cycles (less than 5% of total range)
            if delta < data_range * 0.05:
                continue
            cycles.append({
                "start_x": round(x[i0], 6),
                "end_x": round(x[i1], 6),
                "idx": len(cycles) + 1,
                "duration": round(x[i1] - x[i0], 2),
                "vmin": round(vmin_val, 4),
                "vmax": round(vmax_val, 4),
                "delta": round(delta, 4),
            })

        return json.dumps({
            "cycles": cycles,
            "name": series.get("name", ""),
            "unit": series.get("unit", ""),
        })

    @Slot(str, str, str, result=str)
    def get1553Correlation(self, graph_id: str, col_x_json: str,
                           col_y_json: str) -> str:
        """Compute scatter data + linear regression for two columns.
        Returns JSON: {x:[], y:[], r, slope, intercept, name_x, name_y, unit_x, unit_y}"""
        meta = self._meta.get(graph_id, {})
        log_file = meta.get("log_file", "")
        if not log_file:
            return "{}"
        col_x = json.loads(col_x_json)
        col_y = json.loads(col_y_json)

        data_x = self._load_1553_data(log_file, [col_x])
        data_y = self._load_1553_data(log_file, [col_y])
        sx = data_x.get("series", [])
        sy_list = data_y.get("series", [])
        if not sx or not sy_list:
            return "{}"
        s_x = sx[0]
        s_y = sy_list[0]
        x_time = data_x.get("x", [])
        y_time = data_y.get("x", [])
        x_vals = s_x.get("y", [])
        y_vals = s_y.get("y", [])
        # Align by time — build time→value maps, match common times
        # Use nearest-neighbor matching within tolerance
        if not x_vals or not y_vals:
            return "{}"
        # Build index for y_time
        import bisect
        tol = 0.05  # 50ms tolerance
        paired_x = []
        paired_y = []
        for i, tx in enumerate(x_time):
            idx = bisect.bisect_left(y_time, tx - tol)
            if idx < len(y_time) and abs(y_time[idx] - tx) <= tol:
                vx = x_vals[i]
                vy = y_vals[idx]
                if vx == vx and vy == vy:  # skip NaN
                    paired_x.append(vx)
                    paired_y.append(vy)
        n = len(paired_x)
        if n < 2:
            return "{}"
        # Downsample for rendering (max 10000 points)
        if n > 10000:
            step = n / 10000
            dx = [paired_x[int(i * step)] for i in range(10000)]
            dy = [paired_y[int(i * step)] for i in range(10000)]
        else:
            dx, dy = paired_x, paired_y
        # Linear regression
        sx_sum = sum(paired_x)
        sy_sum = sum(paired_y)
        sxy = sum(a * b for a, b in zip(paired_x, paired_y))
        sx2 = sum(a * a for a in paired_x)
        sy2 = sum(b * b for b in paired_y)
        mean_x = sx_sum / n
        mean_y = sy_sum / n
        denom = sx2 - (sx_sum ** 2) / n
        slope = (sxy - sx_sum * sy_sum / n) / denom if denom else 0
        intercept = mean_y - slope * mean_x
        # Pearson r
        num = n * sxy - sx_sum * sy_sum
        d1 = (n * sx2 - sx_sum ** 2) ** 0.5
        d2 = (n * sy2 - sy_sum ** 2) ** 0.5
        r = num / (d1 * d2) if d1 and d2 else 0
        return json.dumps({
            "x": [round(v, 6) for v in dx],
            "y": [round(v, 6) for v in dy],
            "r": round(r, 6),
            "slope": round(slope, 6),
            "intercept": round(intercept, 6),
            "name_x": s_x.get("name", ""),
            "name_y": s_y.get("name", ""),
            "unit_x": s_x.get("unit", ""),
            "unit_y": s_y.get("unit", ""),
            "n": n,
        })

    @Slot(str, str, int, result=str)
    def get1553ChartData(self, graph_id: str, columns_json: str,
                         max_points: int = 10000):
        """Return chart data for QML Canvas rendering.
        Downsamples to max_points for smooth rendering.
        Returns JSON: {x:[], series:[{y:[], name, unit, color}],
                       xmin, xmax, ymin, ymax}"""
        meta = self._meta.get(graph_id, {})
        log_file = meta.get("log_file", "")
        if not log_file:
            return "{}"
        cols = json.loads(columns_json)
        if not cols:
            return "{}"
        # Cache chart source data keyed by (file, columns) to avoid re-parsing
        cache_key = (log_file, tuple(cols))
        _cdc = getattr(self, "_chart_data_cache", {})
        if cache_key in _cdc:
            data = _cdc[cache_key]
        else:
            data = self._load_1553_data(log_file, cols)
            self._chart_data_cache = {cache_key: data}  # keep only latest
        x = data.get("x", [])
        raw_series = data.get("series", [])
        if not x or not raw_series:
            return "{}"

        n = len(x)
        # Downsample if too many points
        if n > max_points:
            # Use LTTB for continuous series, fixed-step for step/enum
            has_continuous = any(
                s.get("_field_type", "numeric") not in ("enum", "flag")
                for s in raw_series
            )
            if has_continuous:
                indices = self._lttb_downsample(x, raw_series, max_points)
            else:
                step = n / max_points
                indices = [int(i * step) for i in range(max_points)]
                if indices[-1] != n - 1:
                    indices.append(n - 1)
            dx = [x[i] for i in indices]
        else:
            indices = None
            dx = x

        xmin = dx[0] if dx else 0
        xmax = dx[-1] if dx else 1
        ymin = float("inf")
        ymax = float("-inf")

        series_out = []
        for si, s in enumerate(raw_series):
            sy = s.get("y", [])
            if indices:
                dy = [sy[i] for i in indices if i < len(sy)]
            else:
                dy = sy
            for v in dy:
                if v == v:  # skip NaN
                    if v < ymin:
                        ymin = v
                    if v > ymax:
                        ymax = v
            color = self._CHART_COLORS[si % len(self._CHART_COLORS)]
            ft = s.get("_field_type", "numeric")
            series_out.append({
                "y": dy,
                "name": s.get("name", ""),
                "unit": s.get("unit", ""),
                "color": color,
                "chartType": "step" if ft in ("enum", "flag") else "line",
            })

        if ymin == float("inf"):
            ymin, ymax = 0, 1
        yr = ymax - ymin
        if yr == 0:
            yr = 1
        ymin -= yr * 0.02
        ymax += yr * 0.02

        # Retrieve t0 (base timestamp in total seconds) for timestamp axis
        cache = getattr(self, "_1553_cache", None)
        t0_abs = cache.get("t0", 0) if cache else 0

        return json.dumps({
            "x": dx,
            "series": series_out,
            "xmin": xmin, "xmax": xmax,
            "ymin": ymin, "ymax": ymax,
            "t0": t0_abs,
        })

    @Slot(str, str, int, str, result=str)
    def get1553TimelineData(self, graph_ids_json: str, columns_json: str,
                            max_points: int, mode: str):
        """Merge multiple graphs onto a shared timeline (any format).
        mode: 'gaps' (real timestamps with gaps) or 'consecutive' (no gaps).
        Returns JSON: {x, series, xmin, xmax, ymin, ymax, t0, segments}."""
        graph_ids = json.loads(graph_ids_json)
        cols = json.loads(columns_json)
        if not graph_ids or not cols:
            return "{}"

        # Load each graph's data (dispatching by format)
        segments = []
        for gid in graph_ids:
            meta = self._meta.get(gid, {})
            log_file = meta.get("log_file", "")
            if not log_file:
                continue
            fmt = meta.get("format", "")
            if fmt == "1553":
                data = self._load_1553_data(log_file, cols)
            elif fmt == "com":
                data = self._load_com_data(log_file, cols)
            else:
                data = self._load_multicol_data(log_file, cols)
            x = data.get("x", [])
            raw_series = data.get("series", [])
            seg_t0 = data.get("t0", 0)
            if not x or not raw_series:
                continue
            segments.append({
                "gid": gid,
                "name": meta.get("name", gid),
                "t0": seg_t0,
                "x": x,
                "series": raw_series,
                "duration": x[-1] - x[0] if len(x) > 1 else 0,
            })

        if not segments:
            return "{}"

        # Sort by absolute time
        segments.sort(key=lambda s: s["t0"])

        num_series = len(segments[0]["series"])
        combined_x = []
        combined_series = [[] for _ in range(num_series)]
        segment_info = []
        nan = float("nan")

        if mode == "gaps":
            global_t0 = segments[0]["t0"]
            for i, seg in enumerate(segments):
                if i > 0:
                    # NaN separator between segments
                    combined_x.append(nan)
                    for si in range(num_series):
                        combined_series[si].append(nan)
                offset = seg["t0"] - global_t0
                start_x = offset + seg["x"][0] if seg["x"] else offset
                for xi in seg["x"]:
                    combined_x.append(offset + xi)
                for si in range(num_series):
                    if si < len(seg["series"]):
                        combined_series[si].extend(seg["series"][si]["y"])
                    else:
                        combined_series[si].extend([nan] * len(seg["x"]))
                end_x = offset + seg["x"][-1] if seg["x"] else offset
                segment_info.append({
                    "graphId": seg["gid"],
                    "name": seg["name"],
                    "startX": start_x,
                    "endX": end_x,
                })
        else:
            # Consecutive mode: no gaps
            cursor = 0.0
            gap = 0.5  # small visual gap between segments
            for i, seg in enumerate(segments):
                if i > 0:
                    combined_x.append(nan)
                    for si in range(num_series):
                        combined_series[si].append(nan)
                start_x = cursor
                x0 = seg["x"][0] if seg["x"] else 0
                for xi in seg["x"]:
                    combined_x.append(cursor + (xi - x0))
                for si in range(num_series):
                    if si < len(seg["series"]):
                        combined_series[si].extend(seg["series"][si]["y"])
                    else:
                        combined_series[si].extend([nan] * len(seg["x"]))
                end_x = cursor + seg["duration"]
                segment_info.append({
                    "graphId": seg["gid"],
                    "name": seg["name"],
                    "startX": start_x,
                    "endX": end_x,
                })
                cursor = end_x + gap

        # Compute bounds (ignoring NaN)
        valid_x = [v for v in combined_x if v == v]
        if not valid_x:
            return "{}"
        xmin = valid_x[0]
        xmax = valid_x[-1]
        ymin = float("inf")
        ymax = float("-inf")

        # Downsample if needed
        n = len(combined_x)
        if n > max_points:
            # Build index list preserving NaN separators
            nan_indices = set()
            data_indices = []
            for idx_i in range(n):
                if combined_x[idx_i] != combined_x[idx_i]:
                    nan_indices.add(idx_i)
                else:
                    data_indices.append(idx_i)
            # Subsample data indices
            data_n = len(data_indices)
            target = max_points - len(nan_indices)
            if target < 2:
                target = 2
            if data_n > target:
                step = data_n / target
                sampled = [data_indices[int(i * step)] for i in range(target)]
                if sampled[-1] != data_indices[-1]:
                    sampled.append(data_indices[-1])
            else:
                sampled = data_indices
            # Combine NaN indices and sampled data indices, sorted
            keep = sorted(set(sampled) | nan_indices)
            dx = [combined_x[i] for i in keep]
            dy_lists = [[combined_series[si][i] for i in keep]
                        for si in range(num_series)]
        else:
            dx = combined_x
            dy_lists = [combined_series[si] for si in range(num_series)]

        series_out = []
        for si in range(num_series):
            dy = dy_lists[si]
            s_def = segments[0]["series"][si] if si < len(segments[0]["series"]) else {}
            for v in dy:
                if v == v:
                    if v < ymin:
                        ymin = v
                    if v > ymax:
                        ymax = v
            color = self._CHART_COLORS[si % len(self._CHART_COLORS)]
            ft = s_def.get("_field_type", "numeric")
            series_out.append({
                "y": dy,
                "name": s_def.get("name", ""),
                "unit": s_def.get("unit", ""),
                "color": color,
                "chartType": "step" if ft in ("enum", "flag") else "line",
            })

        if ymin == float("inf"):
            ymin, ymax = 0, 1
        yr = ymax - ymin
        if yr == 0:
            yr = 1
        ymin -= yr * 0.02
        ymax += yr * 0.02

        return json.dumps({
            "x": dx,
            "series": series_out,
            "xmin": xmin, "xmax": xmax,
            "ymin": ymin, "ymax": ymax,
            "t0": segments[0]["t0"],
            "segments": segment_info,
        })

    @Slot(str, str, str, result=str)
    def export1553ChartCsv(self, graph_id: str, columns_json: str,
                           filepath: str):
        """Export current 1553 chart data to CSV. Returns '' on success or error."""
        try:
            meta = self._meta.get(graph_id, {})
            log_file = meta.get("log_file", "")
            if not log_file:
                return "No log file"
            cols = json.loads(columns_json)
            if not cols:
                return "No columns"
            data = self._load_1553_data(log_file, cols)
            x = data.get("x", [])
            series = data.get("series", [])
            if not x:
                return "No data"
            with open(filepath, "w", encoding="utf-8", newline="") as f:
                header = ["Time(s)"] + [s["name"] for s in series]
                f.write(",".join(header) + "\n")
                for i in range(len(x)):
                    row = [f"{x[i]:.6f}"]
                    for s in series:
                        y = s["y"]
                        v = y[i] if i < len(y) else float("nan")
                        row.append(f"{v}" if v == v else "")
                    f.write(",".join(row) + "\n")
            return ""
        except Exception as e:
            return str(e)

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
        exts = (".csv", ".log", ".txt", ".xls", ".raw")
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

    # ═══════════════════════════════════════════════════════
    #  CHARTS TAB — ADVANCED ANALYSIS METHODS
    # ═══════════════════════════════════════════════════════

    @Slot(str, str, int, result=str)
    def segmentedTrend1553(self, graph_id: str, columns_json: str,
                           n_segments: int = 4) -> str:
        """Compute piecewise linear trend for selected series.
        Divides data into n_segments intervals, fits a line to each.
        Returns JSON: {segments: [{start_x, end_x, slope, intercept, start_y, end_y, series_name}]}"""
        meta = self._meta.get(graph_id, {})
        log_file = meta.get("log_file", "")
        if not log_file:
            return json.dumps({"segments": []})
        cols = json.loads(columns_json)
        if not cols:
            return json.dumps({"segments": []})
        data = self._load_1553_data(log_file, cols)
        x = data.get("x", [])
        raw_series = data.get("series", [])
        if not x:
            return json.dumps({"segments": []})
        n_segments = max(2, min(n_segments, 20))
        all_segs = []
        for s in raw_series:
            if s.get("_field_type", "numeric") in ("enum", "flag"):
                continue
            sy = s.get("y", [])
            n = min(len(x), len(sy))
            if n < n_segments * 5:
                continue
            seg_size = n // n_segments
            name = s.get("name", "")
            for si in range(n_segments):
                i0 = si * seg_size
                i1 = (si + 1) * seg_size if si < n_segments - 1 else n
                xs = x[i0:i1]
                ys = sy[i0:i1]
                # Filter NaN
                pairs = [(xs[p], ys[p]) for p in range(len(xs)) if ys[p] == ys[p]]
                if len(pairs) < 3:
                    continue
                mx = sum(a for a, _ in pairs) / len(pairs)
                my = sum(b for _, b in pairs) / len(pairs)
                sxx = sum((a - mx) ** 2 for a, _ in pairs)
                sxy = sum((a - mx) * (b - my) for a, b in pairs)
                slope = sxy / sxx if sxx > 0 else 0
                intercept = my - slope * mx
                sx = pairs[0][0]
                ex = pairs[-1][0]
                all_segs.append({
                    "start_x": round(sx, 6), "end_x": round(ex, 6),
                    "slope": round(slope, 6), "intercept": round(intercept, 4),
                    "start_y": round(slope * sx + intercept, 4),
                    "end_y": round(slope * ex + intercept, 4),
                    "series_name": name,
                })
            # Only process first numeric series
            break
        return json.dumps({"segments": all_segs})

    @Slot(str, str, str, float, float, float, float, result=str)
    def export1553VisibleCsv(self, graph_id: str, columns_json: str,
                              filepath: str,
                              x_min: float, x_max: float,
                              y_min: float, y_max: float) -> str:
        """Export only the visible (zoomed) portion of chart data to CSV.
        Returns '' on success or error string."""
        try:
            meta = self._meta.get(graph_id, {})
            log_file = meta.get("log_file", "")
            if not log_file:
                return "No log file"
            cols = json.loads(columns_json)
            if not cols:
                return "No columns"
            data = self._load_1553_data(log_file, cols)
            x = data.get("x", [])
            series = data.get("series", [])
            if not x:
                return "No data"
            os.makedirs(os.path.dirname(filepath), exist_ok=True)
            with open(filepath, "w", encoding="utf-8", newline="") as f:
                header = ["Time(s)"] + [s["name"] for s in series]
                f.write(",".join(header) + "\n")
                for i in range(len(x)):
                    if x[i] < x_min or x[i] > x_max:
                        continue
                    row = [f"{x[i]:.6f}"]
                    for s in series:
                        y = s["y"]
                        v = y[i] if i < len(y) else float("nan")
                        row.append(f"{v}" if v == v else "")
                    f.write(",".join(row) + "\n")
            return ""
        except Exception as e:
            return str(e)

    @Slot(str, str, str, result=str)
    def generate1553HtmlReport(self, graph_id: str, columns_json: str,
                                filepath: str) -> str:
        """Generate a standalone HTML report with chart data, stats, and thresholds.
        Returns '' on success or error string."""
        try:
            meta = self._meta.get(graph_id, {})
            log_file = meta.get("log_file", "")
            if not log_file:
                return "No log file"
            cols = json.loads(columns_json)
            data = self._load_1553_data(log_file, cols)
            x = data.get("x", [])
            series = data.get("series", [])
            if not x:
                return "No data"
            name = meta.get("name", graph_id)
            thresholds_json = meta.get("thresholds", "[]")
            # Compute stats per series
            import math
            stats = []
            for s in series:
                sy = s.get("y", [])
                valid = [v for v in sy if v == v]
                if not valid:
                    stats.append({"name": s["name"], "count": 0})
                    continue
                mn = min(valid)
                mx_v = max(valid)
                avg = sum(valid) / len(valid)
                variance = sum((v - avg) ** 2 for v in valid) / len(valid)
                std = math.sqrt(variance) if variance > 0 else 0
                stats.append({
                    "name": s["name"], "unit": s.get("unit", ""),
                    "count": len(valid), "min": round(mn, 4), "max": round(mx_v, 4),
                    "mean": round(avg, 4), "std": round(std, 4),
                    "range": round(mx_v - mn, 4),
                })
            # Build HTML
            html_parts = [
                "<!DOCTYPE html><html><head><meta charset='utf-8'>",
                "<title>Informe - " + name + "</title>",
                "<style>",
                "body{font-family:Segoe UI,sans-serif;background:#1e1e2e;color:#e2e8f0;margin:20px}",
                "h1{color:#06b6d4}h2{color:#7c3aed;border-bottom:1px solid #334155;padding-bottom:4px}",
                "table{border-collapse:collapse;width:100%;margin:10px 0}",
                "th,td{border:1px solid #334155;padding:6px 10px;text-align:right}",
                "th{background:#282840;color:#06b6d4}",
                "tr:nth-child(even){background:#1e293b}",
                ".good{color:#22c55e}.warn{color:#f59e0b}.bad{color:#ef4444}",
                ".meta{color:#94a3b8;font-size:0.9em}",
                "canvas{background:#0f172a;border-radius:8px;margin:8px 0}",
                "</style></head><body>",
                f"<h1>📊 Informe: {name}</h1>",
                f"<p class='meta'>Archivo: {os.path.basename(log_file)}<br>",
                f"Generado: {__import__('datetime').datetime.now().strftime('%Y-%m-%d %H:%M:%S')}<br>",
                f"Puntos de datos: {len(x)} | Series: {len(series)}</p>",
            ]
            # Stats table
            html_parts.append("<h2>📈 Estadísticas por Serie</h2>")
            html_parts.append("<table><tr><th>Serie</th><th>Unidad</th><th>N</th>"
                              "<th>Mín</th><th>Máx</th><th>Media</th><th>Std</th><th>Rango</th></tr>")
            for st in stats:
                if st["count"] == 0:
                    continue
                html_parts.append(f"<tr><td style='text-align:left'>{st['name']}</td>"
                                  f"<td>{st.get('unit','')}</td>"
                                  f"<td>{st['count']}</td>"
                                  f"<td>{st['min']}</td><td>{st['max']}</td>"
                                  f"<td>{st['mean']}</td><td>{st['std']}</td>"
                                  f"<td>{st['range']}</td></tr>")
            html_parts.append("</table>")
            # Threshold analysis
            try:
                th_list = json.loads(thresholds_json) if thresholds_json else []
            except Exception:
                th_list = []
            if th_list:
                html_parts.append("<h2>🔴 Cruces de Umbral</h2>")
                for th in th_list:
                    th_y = th.get("y", 0)
                    th_label = th.get("label", "Límite")
                    html_parts.append(f"<h3>{th_label} = {th_y}</h3>")
                    # Check crossings for first series
                    if series:
                        sy = series[0]["y"]
                        n = min(len(x), len(sy))
                        crossings = []
                        above = sy[0] > th_y if n > 0 and sy[0] == sy[0] else False
                        for i in range(1, n):
                            if sy[i] != sy[i]:
                                continue
                            now_above = sy[i] > th_y
                            if now_above != above:
                                crossings.append({"x": round(x[i], 4),
                                                   "dir": "↑" if now_above else "↓",
                                                   "val": round(sy[i], 4)})
                                above = now_above
                        if crossings:
                            html_parts.append("<table><tr><th>Tiempo</th><th>Dir</th><th>Valor</th></tr>")
                            for cr in crossings[:50]:
                                html_parts.append(f"<tr><td>{cr['x']}</td>"
                                                  f"<td>{cr['dir']}</td>"
                                                  f"<td>{cr['val']}</td></tr>")
                            html_parts.append("</table>")
                            if len(crossings) > 50:
                                html_parts.append(f"<p class='meta'>... +{len(crossings)-50} cruces más</p>")
                        else:
                            html_parts.append("<p class='meta'>Sin cruces detectados</p>")
            # Inline chart (SVG polyline)
            if x and series:
                chart_w, chart_h = 900, 300
                x_min_v, x_max_v = x[0], x[-1]
                x_range = x_max_v - x_min_v if x_max_v > x_min_v else 1
                chart_colors = ["#06b6d4", "#ef4444", "#22c55e", "#f59e0b", "#ec4899",
                                "#8b5cf6", "#3b82f6", "#10b981"]
                html_parts.append("<h2>📉 Gráfica</h2>")
                html_parts.append(f"<svg width='{chart_w}' height='{chart_h}' "
                                  f"style='background:#0f172a;border-radius:8px'>")
                pad = 50
                pw = chart_w - pad * 2
                ph = chart_h - pad * 2
                # Compute global y range
                all_valid = []
                for s in series:
                    all_valid.extend(v for v in s["y"] if v == v)
                if all_valid:
                    gy_min = min(all_valid)
                    gy_max = max(all_valid)
                else:
                    gy_min, gy_max = 0, 1
                gy_range = gy_max - gy_min if gy_max > gy_min else 1
                for si, s in enumerate(series):
                    sy = s["y"]
                    col = chart_colors[si % len(chart_colors)]
                    step = max(1, len(x) // 1000)
                    points = []
                    for i in range(0, min(len(x), len(sy)), step):
                        if sy[i] != sy[i]:
                            continue
                        px = pad + ((x[i] - x_min_v) / x_range) * pw
                        py = pad + ph - ((sy[i] - gy_min) / gy_range) * ph
                        points.append(f"{px:.1f},{py:.1f}")
                    if points:
                        html_parts.append(f"<polyline points='{' '.join(points)}' "
                                          f"fill='none' stroke='{col}' stroke-width='1.5'/>")
                        # Legend
                        ly = pad + 14 * si
                        html_parts.append(f"<rect x='{pad}' y='{ly}' width='10' height='10' "
                                          f"fill='{col}'/>"
                                          f"<text x='{pad+14}' y='{ly+9}' fill='#e2e8f0' "
                                          f"font-size='10'>{s['name']}</text>")
                html_parts.append("</svg>")
            html_parts.append("<hr><p class='meta'>Generado por GRAPS_LOGS_BMS</p>")
            html_parts.append("</body></html>")
            os.makedirs(os.path.dirname(filepath), exist_ok=True)
            with open(filepath, "w", encoding="utf-8") as f:
                f.write("\n".join(html_parts))
            return ""
        except Exception as e:
            return str(e)

    @Slot(str, str, str, result=str)
    def getThresholdCrossingsTable(self, graph_id: str, columns_json: str,
                                    thresholds_json: str) -> str:
        """Compute detailed threshold crossing table for all thresholds.
        Returns JSON: {crossings: [{threshold_label, threshold_y, series_name,
            time, direction, value, duration_above, duration_below, max_exceedance}]}"""
        meta = self._meta.get(graph_id, {})
        log_file = meta.get("log_file", "")
        if not log_file:
            return json.dumps({"crossings": [], "summary": []})
        cols = json.loads(columns_json)
        data = self._load_1553_data(log_file, cols)
        x = data.get("x", [])
        series = data.get("series", [])
        try:
            th_list = json.loads(thresholds_json) if thresholds_json else []
        except Exception:
            th_list = []
        if not x or not th_list:
            return json.dumps({"crossings": [], "summary": []})
        all_crossings = []
        summaries = []
        for th in th_list:
            th_y = th.get("y", 0)
            th_label = th.get("label", "Límite")
            th_color = th.get("color", "#ef4444")
            for s in series:
                if s.get("_field_type", "numeric") in ("enum", "flag"):
                    continue
                sy = s.get("y", [])
                n = min(len(x), len(sy))
                if n < 2:
                    continue
                name = s.get("name", "")
                above = False
                cross_count = 0
                time_above = 0.0
                time_below = 0.0
                max_exceed = 0.0
                last_cross_x = x[0]
                # Init above/below
                for i in range(n):
                    if sy[i] == sy[i]:
                        above = sy[i] > th_y
                        last_cross_x = x[i]
                        break
                for i in range(1, n):
                    if sy[i] != sy[i]:
                        continue
                    now_above = sy[i] > th_y
                    dt = x[i] - x[max(0, i - 1)]
                    if above:
                        time_above += dt
                        exceed = sy[i] - th_y
                        if exceed > max_exceed:
                            max_exceed = exceed
                    else:
                        time_below += dt
                    if now_above != above:
                        cross_count += 1
                        all_crossings.append({
                            "threshold_label": th_label,
                            "threshold_y": round(th_y, 4),
                            "threshold_color": th_color,
                            "series_name": name,
                            "time": round(x[i], 4),
                            "direction": "up" if now_above else "down",
                            "value": round(sy[i], 4),
                        })
                        above = now_above
                summaries.append({
                    "threshold_label": th_label,
                    "threshold_y": round(th_y, 4),
                    "series_name": name,
                    "total_crossings": cross_count,
                    "time_above": round(time_above, 2),
                    "time_below": round(time_below, 2),
                    "max_exceedance": round(max_exceed, 4),
                })
                break  # only first numeric series per threshold
        return json.dumps({"crossings": all_crossings, "summary": summaries})

    @Slot(str, str, result=str)
    def getEnhancedCycleStats(self, graph_id: str, columns_json: str) -> str:
        """Enhanced cycle analysis with per-cycle statistics and degradation rate.
        Returns JSON: {cycles: [{idx, start_x, end_x, duration, vmin, vmax, delta,
            mean, energy_proxy}], degradation_rate, trend_slope, name, unit}"""
        raw = self.detect1553Cycles(graph_id, columns_json)
        base = json.loads(raw)
        cycles = base.get("cycles", [])
        if not cycles:
            return raw
        meta = self._meta.get(graph_id, {})
        log_file = meta.get("log_file", "")
        cols = json.loads(columns_json)
        data = self._load_1553_data(log_file, cols)
        x = data.get("x", [])
        raw_series = data.get("series", [])
        series = None
        for s in raw_series:
            if s.get("_field_type", "numeric") not in ("enum", "flag"):
                series = s
                break
        if not series:
            return raw
        sy = series["y"]
        n = min(len(x), len(sy))
        # Enhance each cycle with mean + energy proxy
        for c in cycles:
            sx, ex = c["start_x"], c["end_x"]
            vals = [sy[i] for i in range(n)
                    if sx <= x[i] <= ex and sy[i] == sy[i]]
            if vals:
                c["mean"] = round(sum(vals) / len(vals), 4)
                # energy proxy: integral approximation (area under curve)
                c["energy_proxy"] = round(c["mean"] * c["duration"], 2)
            else:
                c["mean"] = 0
                c["energy_proxy"] = 0
        # Compute degradation rate (slope of peak values across cycles)
        if len(cycles) >= 2:
            peaks = [(c["idx"], c["vmax"]) for c in cycles]
            n_c = len(peaks)
            mx = sum(p[0] for p in peaks) / n_c
            my = sum(p[1] for p in peaks) / n_c
            sxx = sum((p[0] - mx) ** 2 for p in peaks)
            sxy = sum((p[0] - mx) * (p[1] - my) for p in peaks)
            trend_slope = sxy / sxx if sxx > 0 else 0
            # Degradation rate as % change per cycle
            if peaks[0][1] != 0:
                degradation = (trend_slope / peaks[0][1]) * 100
            else:
                degradation = 0
        else:
            trend_slope = 0
            degradation = 0
        base["cycles"] = cycles
        base["degradation_rate"] = round(degradation, 4)
        base["trend_slope"] = round(trend_slope, 6)
        return json.dumps(base)

    # ═══════════════════════════════════════════════════════════
    #  BMS Charts — dynamic analysis charts from .raw data
    # ═══════════════════════════════════════════════════════════

    def _load_bms_full(self, graph_id: str):
        """Load ALL battery module + HK data for BMS charts. Cached."""
        cache = getattr(self, "_bms_full_cache", None)
        if cache and cache.get("graph_id") == graph_id:
            return cache

        meta = self._meta.get(graph_id, {})
        filepath = meta.get("log_file", "")
        if not filepath:
            return None

        bat = self._ICD_BAT_MODULE
        n_cells = bat["n_modules"]
        fields = bat["fields"]

        # Per-cell keys used by the unified BMS chart pipeline. Base keys come
        # from the 1553 BAT_MODULE ICD; COM15 logs add firmware-reported
        # filtered params (r0, r, c, q).
        _base_cell_keys = [f["name"].lower() for f in fields]
        _extra_cell_keys = ["r0", "r_mohm", "c_mf", "q_cell"]
        _all_cell_keys = _base_cell_keys + _extra_cell_keys

        times = []
        cells = {i: {k: [] for k in _all_cell_keys} for i in range(n_cells)}
        hk_times = []
        hk_domain = []
        hk_balance = []
        t0 = None
        bat_buf = {}
        bat_time = None

        is_com15 = (self._is_com_log(filepath)
                    and self._detect_com_subtype(filepath) == "com15")

        if is_com15:
            c2c_events: list = []
            p2c_events: list = []
            recal_events: list = []
            newq_events: list = []

            # Each "frame" = one Update-parameters cycle. We coalesce per-cell
            # samples that share the same timestamp (or are close in time)
            # into a single frame index.
            frame_map: dict = {}   # ts_float -> frame index
            frame_cells: list = []  # [{cid: {key: val}}, ...]
            frame_times_abs: list = []

            def _frame_for(ts: float) -> int:
                # Match by exact timestamp second; each second = new frame
                idx = frame_map.get(ts)
                if idx is None:
                    idx = len(frame_times_abs)
                    frame_map[ts] = idx
                    frame_times_abs.append(ts)
                    frame_cells.append({})
                return idx

            def _set_cell(fr: int, cid: int, key: str, val: float):
                d = frame_cells[fr].setdefault(cid, {})
                d[key] = val

            try:
                current_ts = None
                prev_text = ""
                with open(filepath, "r", encoding="utf-8", errors="replace") as f:
                    for raw_line in f:
                        line = raw_line.strip()
                        if not line:
                            continue
                        # Standalone timestamp marker
                        if (line.startswith("[") and line.endswith("]")
                                and len(line) == 21):
                            try:
                                current_ts = self._parse_com_timestamp(line)
                            except (ValueError, IndexError):
                                pass
                            continue
                        # Inline timestamp
                        ts_match = re.match(
                            r'\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\]\s*(.*)',
                            line)
                        if ts_match:
                            try:
                                current_ts = self._parse_com_timestamp(
                                    ts_match.group(1))
                            except (ValueError, IndexError):
                                pass
                            line = ts_match.group(2).strip()
                            if not line:
                                continue
                        if current_ts is None:
                            continue

                        # ── Events ──
                        if "C2C established successfully" in line:
                            # "... Injected Cell ID; N; Voltage (mV); V1; Sinked Cell ID; M; Voltage (mV); V2"
                            m_inj = re.search(
                                r'Injected\s+Cell\s+ID\s*;\s*(\d+)', line)
                            m_sink = re.search(
                                r'Sinked\s+Cell\s+ID\s*;\s*(\d+)', line)
                            if m_inj:
                                c2c_events.append({
                                    "t": current_ts,
                                    "cell_inj": int(m_inj.group(1)),
                                    "cell_sink": (int(m_sink.group(1))
                                                  if m_sink else 0),
                                })
                        elif "P2C established successfully" in line:
                            m_inj = re.search(
                                r'Cell\s+ID\s*;\s*(\d+)', line)
                            if m_inj:
                                p2c_events.append({
                                    "t": current_ts,
                                    "cell_inj": int(m_inj.group(1)),
                                })
                        elif "RECALIBRATION" in line:
                            recal_events.append(current_ts)
                        elif "Obtained new Q" in line:
                            newq_events.append(current_ts)

                        # ── Per-cell Temperature ──
                        tm = re.search(
                            r'Cell ID \[\d+-\d+\];\s*(\d+);\s*Temperature \(C\);\s*(-?[\d.]+)',
                            line)
                        if tm:
                            cid = int(tm.group(1)) - 1
                            if 0 <= cid < n_cells:
                                fr = _frame_for(current_ts)
                                _set_cell(fr, cid, "temperature",
                                          float(tm.group(2)))
                            continue

                        # ── Per-cell SOC / SOH C / SOH R ──
                        cm = re.match(
                            r'Cell ID\s*;\s*(\d+)\s*;'
                            r'\s*SOC \(%\)\s*;\s*([\d.]+)\s*;'
                            r'\s*SOH C \(%\)\s*;\s*([\d.]+)\s*;'
                            r'\s*SOH R \(%\)\s*;\s*([\d.]+)',
                            line)
                        if cm:
                            cid = int(cm.group(1)) - 1
                            if 0 <= cid < n_cells:
                                fr = _frame_for(current_ts)
                                _set_cell(fr, cid, "soc", float(cm.group(2)))
                                _set_cell(fr, cid, "sohc", float(cm.group(3)))
                                _set_cell(fr, cid, "sohr", float(cm.group(4)))
                            continue

                        # ── Per-cell R0 / R / C (firmware filtered) ──
                        pm = re.match(
                            r'Cell ID\s*;\s*(\d+)\s*;'
                            r'\s*R0 \(mOhm\)\s*;\s*([\d.]+)\s*;'
                            r'\s*R \(mOhm\)\s*;\s*([\d.]+)\s*;'
                            r'\s*C \(mF\)\s*;\s*([\d.]+)',
                            line)
                        if pm:
                            cid = int(pm.group(1)) - 1
                            if 0 <= cid < n_cells:
                                fr = _frame_for(current_ts)
                                _set_cell(fr, cid, "r0", float(pm.group(2)))
                                _set_cell(fr, cid, "r_mohm", float(pm.group(3)))
                                _set_cell(fr, cid, "c_mf", float(pm.group(4)))
                            continue

                        # ── Per-cell Q ──
                        qm = re.match(
                            r'Cell ID\s*;\s*(\d+)\s*;\s*Q\s*;\s*([\d.]+)',
                            line)
                        if qm:
                            cid = int(qm.group(1)) - 1
                            if 0 <= cid < n_cells:
                                fr = _frame_for(current_ts)
                                _set_cell(fr, cid, "q_cell",
                                          float(qm.group(2)))
                            continue
            except Exception:
                pass

            nan = float("nan")
            if frame_times_abs:
                t0 = frame_times_abs[0]
                for i, t_abs in enumerate(frame_times_abs):
                    times.append(t_abs - t0)
                    fc = frame_cells[i]
                    for ci in range(n_cells):
                        fd = fc.get(ci, {})
                        for k in _all_cell_keys:
                            cells[ci][k].append(fd.get(k, nan))

            result = {
                "graph_id": graph_id,
                "times": times,
                "t0": t0 or 0,
                "cells": cells,
                "hk_times": hk_times,
                "hk_domain": hk_domain,
                "hk_balance": hk_balance,
                "is_com15": True,
                "c2c_events": c2c_events,
                "p2c_events": p2c_events,
                "recal_events": recal_events,
                "newq_events": newq_events,
            }
            self._bms_full_cache = result
            return result

        is_raw = self._is_1553_raw(filepath)

        if is_raw:
            c1553 = getattr(self, "_1553_cache", None)
            cached_records = c1553.get("records") if c1553 else None

            if cached_records:
                record_iter = (
                    (rec["time"], rec["cw"], rec.get("words_int", []))
                    for rec in cached_records
                    if rec.get("cw") is not None
                )
            else:
                record_iter = self._iter_raw_file_records(filepath)

            for time_s, cw, words in record_iter:
                sa = cw["sa"]
                tr = cw["tr"]

                # HK Telemetry (SA=3, T)
                if sa == 3 and tr == "T" and len(words) >= 6:
                    domain = self._extract_1553_bits(words, 2, 2)
                    balance = self._extract_1553_bits(words, 27, 2)
                    if t0 is None:
                        t0 = time_s
                    hk_times.append(time_s - t0)
                    hk_domain.append(domain)
                    hk_balance.append(balance)

                # Battery Module accumulation
                if tr == "T" and sa in bat["sas"]:
                    if sa == bat["code_sa"] and words and words[0] == bat["code"]:
                        bat_buf = {sa: words}
                        bat_time = time_s
                    elif bat_buf:
                        bat_buf[sa] = words

                    if len(bat_buf) == len(bat["sas"]):
                        payload = bat_buf[bat["sas"][0]][1:]
                        for s in bat["sas"][1:]:
                            payload.extend(bat_buf.get(s, []))
                        if t0 is None:
                            t0 = bat_time
                        times.append(bat_time - t0)
                        for ci in range(n_cells):
                            for fd in fields:
                                val = self._bat_module_extract(payload, ci, fd)
                                cells[ci][fd["name"].lower()].append(val)
                        bat_buf = {}
        else:
            # Text log parsing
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
                            cwp = self._parse_1553_cw(stripped)
                            if cwp:
                                current_sa = cwp["sa"]
                                current_tr = cwp["tr"]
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
                            # HK
                            if current_sa == 3 and current_tr == "T" and len(words) >= 6:
                                domain = self._extract_1553_bits(words, 2, 2)
                                balance = self._extract_1553_bits(words, 27, 2)
                                if t0 is None:
                                    t0 = current_time
                                hk_times.append(current_time - t0)
                                hk_domain.append(domain)
                                hk_balance.append(balance)
                            # Battery Module
                            if (current_tr == "T"
                                    and current_sa in bat["sas"]):
                                if (current_sa == bat["code_sa"]
                                        and words and words[0] == bat["code"]):
                                    bat_buf = {current_sa: words}
                                    bat_time = current_time
                                elif bat_buf:
                                    bat_buf[current_sa] = words
                                if len(bat_buf) == len(bat["sas"]):
                                    payload = bat_buf[bat["sas"][0]][1:]
                                    for s in bat["sas"][1:]:
                                        payload.extend(bat_buf.get(s, []))
                                    if t0 is None:
                                        t0 = bat_time
                                    times.append(bat_time - t0)
                                    for ci in range(n_cells):
                                        for fd in fields:
                                            val = self._bat_module_extract(
                                                payload, ci, fd)
                                            cells[ci][fd["name"].lower()].append(val)
                                    bat_buf = {}
                            current_time = None
                            current_sa = None
                            current_tr = None
            except Exception:
                pass

        result = {
            "graph_id": graph_id,
            "times": times,
            "t0": t0 or 0,
            "cells": cells,
            "hk_times": hk_times,
            "hk_domain": hk_domain,
            "hk_balance": hk_balance,
        }
        self._bms_full_cache = result
        return result

    @Slot(str, result=str)
    def getBmsLogType(self, graph_id: str) -> str:
        """Return log family for the given chart: 'com15', '1553-raw',
        '1553-text' or '' if unknown. Used by QML to enable/disable BMS
        menu items."""
        meta = self._meta.get(graph_id, {})
        filepath = meta.get("log_file", "")
        if not filepath:
            return ""
        if self._is_com_log(filepath):
            return self._detect_com_subtype(filepath) or "com"
        if self._is_1553_raw(filepath):
            return "1553-raw"
        if self._is_1553_text_log(filepath):
            return "1553-text"
        return ""

    @Slot(str, str, int, result=str)
    def getBmsChartData(self, graph_id: str, chart_type: str,
                        group: int = -1) -> str:
        """Return JSON chart data for BMS analysis in the same format as
        ``get1553ChartData`` so it can be rendered directly in chartCanvas.

        Returns ``{x, series, t0, xmin, xmax, ymin, ymax,
                    bmsTitle, bmsTrendLines, bmsStatusLabels, bmsSummary}``
        """
        import math

        data = self._load_bms_full(graph_id)
        if not data or not data["times"]:
            return "{}"

        times = data["times"]
        cells = data["cells"]
        n_points = len(times)
        nan = float("nan")
        is_com15 = bool(data.get("is_com15"))

        # Chart types that require bus-continuous data (HK Domain, per-cell V/I)
        # and are therefore NOT available for COM15 text logs.
        _COM15_UNAVAILABLE = {
            "eoc_eod_time", "eoc_eod_cycle",
            "eoc_soc_time", "eoc_soc_cycle",
            "voc_time", "voc_cycles",
            "balance_timeline",
        }
        if is_com15 and chart_type in _COM15_UNAVAILABLE:
            return json.dumps({
                "error": (
                    "Esta gráfica requiere datos continuos del bus 1553 "
                    "(Dominio/Corriente por celda) y no puede generarse "
                    "desde un log COM15."
                )
            })

        COLORS_24 = [
            "#ef4444", "#f97316", "#f59e0b", "#eab308",
            "#84cc16", "#22c55e", "#10b981", "#14b8a6",
            "#06b6d4", "#0ea5e9", "#3b82f6", "#6366f1",
            "#8b5cf6", "#a855f7", "#d946ef", "#ec4899",
            "#f43f5e", "#fb923c", "#a3e635", "#34d399",
            "#2dd4bf", "#38bdf8", "#818cf8", "#c084fc",
        ]

        MAX_PTS = 10000

        def _downsample_pair(xs, ys, max_pts=MAX_PTS):
            if len(xs) <= max_pts:
                return xs, ys
            step = len(xs) / max_pts
            xi = [xs[int(i * step)] for i in range(max_pts)]
            yi = [ys[int(i * step)] for i in range(max_pts)]
            return xi, yi

        def _trend_line(xs, ys):
            n = len(xs)
            if n < 2:
                return None
            sx = sum(xs); sy = sum(ys)
            sxy = sum(a * b for a, b in zip(xs, ys))
            sx2 = sum(a * a for a in xs)
            denom = n * sx2 - sx * sx
            if denom == 0:
                return None
            m = (n * sxy - sx * sy) / denom
            b = (sy - m * sx) / n
            return {"x0": xs[0], "y0": m * xs[0] + b,
                    "x1": xs[-1], "y1": m * xs[-1] + b}

        def _pack(shared_x, series_list, title, y_unit="",
                  trend_lines=None, status_labels=None, summary=None,
                  ymin_override=None, ymax_override=None):
            """Build the unified return dict."""
            if not shared_x:
                return "{}"
            xmin = shared_x[0]; xmax = shared_x[-1]
            ymin = math.inf; ymax = -math.inf
            for s in series_list:
                for v in s["y"]:
                    if v != v:
                        continue
                    if v < ymin: ymin = v
                    if v > ymax: ymax = v
            if ymin == math.inf:
                ymin = 0; ymax = 1
            if ymin_override is not None:
                ymin = ymin_override
            if ymax_override is not None:
                ymax = ymax_override
            pad = (ymax - ymin) * 0.05 or 0.5
            if ymin_override is None:
                ymin -= pad
            if ymax_override is None:
                ymax += pad
            out = {
                "x": shared_x,
                "series": series_list,
                "t0": 0,
                "xmin": xmin, "xmax": xmax,
                "ymin": ymin, "ymax": ymax,
                "bmsTitle": title,
            }
            if trend_lines:
                out["bmsTrendLines"] = trend_lines
            if status_labels:
                out["bmsStatusLabels"] = status_labels
            if summary:
                out["bmsSummary"] = summary
            return json.dumps(out)

        # ── SOH R ──
        if chart_type in ("sohr_time", "sohr_cycles"):
            use_time = chart_type == "sohr_time"
            # Collect valid indices across all cells
            valid_set: set[int] = set()
            for ci in range(24):
                sohr = cells[ci].get("sohr", [])
                for i, v in enumerate(sohr):
                    if v == v and v > 0:
                        valid_set.add(i)
            valid_idx = sorted(valid_set)
            if not valid_idx:
                return "{}"
            idx_pos = {idx: pos for pos, idx in enumerate(valid_idx)}
            if use_time:
                shared_x = [times[i] for i in valid_idx]
            else:
                shared_x = list(range(len(valid_idx)))
            shared_x, _ = _downsample_pair(shared_x, shared_x)
            n_shared = len(shared_x)
            series = []
            for ci in range(24):
                sohr = cells[ci].get("sohr", [])
                if not sohr:
                    continue
                full_y = [nan] * len(valid_idx)
                has_any = False
                for i, v in enumerate(sohr):
                    if v == v and v > 0 and i in idx_pos:
                        full_y[idx_pos[i]] = v
                        has_any = True
                if not has_any:
                    continue
                _, yd = _downsample_pair(full_y, full_y, n_shared)
                series.append({
                    "y": yd, "name": f"Cell {ci+1}",
                    "unit": "%", "color": COLORS_24[ci],
                    "chartType": "line",
                })
            title = "SOH R vs " + ("Tiempo" if use_time else "Ciclos")
            return _pack(shared_x, series, title, "%", ymin_override=35, ymax_override=100)

        # ── SOH Summary (R & C) ──
        if chart_type in ("soh_summary_time", "soh_summary_cycles"):
            use_time = chart_type == "soh_summary_time"
            sohr_avg = []; sohc_avg = []; xs = []
            cycle_idx = 0
            for ti in range(n_points):
                sohr_vals = []; sohc_vals = []
                for ci in range(24):
                    sr = cells[ci].get("sohr", [])
                    sc = cells[ci].get("sohc", [])
                    if ti < len(sr) and sr[ti] == sr[ti] and sr[ti] > 0:
                        sohr_vals.append(sr[ti])
                    if ti < len(sc) and sc[ti] == sc[ti] and sc[ti] > 0:
                        sohc_vals.append(sc[ti])
                if sohr_vals or sohc_vals:
                    xs.append(times[ti] if use_time else cycle_idx)
                    cycle_idx += 1
                    sohr_avg.append(sum(sohr_vals)/len(sohr_vals) if sohr_vals else nan)
                    sohc_avg.append(sum(sohc_vals)/len(sohc_vals) if sohc_vals else nan)
            if not xs:
                return "{}"
            xs, sohr_avg = _downsample_pair(xs, sohr_avg)
            _, sohc_avg = _downsample_pair(xs, sohc_avg, len(xs))
            series = [
                {"y": sohr_avg, "name": "SOH R", "unit": "%",
                 "color": "#ef4444", "chartType": "line"},
                {"y": sohc_avg, "name": "SOH C", "unit": "%",
                 "color": "#3b82f6", "chartType": "line"},
            ]
            title = "SOH R & SOH C vs " + ("Tiempo" if use_time else "Ciclos")
            return _pack(xs, series, title, "%", ymin_override=35, ymax_override=100)

        # ── EOC / EOD ──
        if chart_type in ("eoc_eod_time", "eoc_eod_cycle",
                          "eoc_soc_time", "eoc_soc_cycle"):
            hk_times_arr = data["hk_times"]
            hk_domain_arr = data["hk_domain"]
            eoc_times = []; eod_times = []
            for i in range(1, len(hk_domain_arr)):
                if hk_domain_arr[i-1] == 0 and hk_domain_arr[i] == 1:
                    eoc_times.append(hk_times_arr[i])
                elif hk_domain_arr[i-1] == 1 and hk_domain_arr[i] == 0:
                    eod_times.append(hk_times_arr[i])

            def _find_nearest_bat_idx(t_event):
                best_i = 0
                best_d = abs(times[0] - t_event) if times else float("inf")
                for i in range(len(times)):
                    d = abs(times[i] - t_event)
                    if d < best_d:
                        best_d = d; best_i = i
                return best_i

            g_start = group * 8; g_end = g_start + 8
            group_label = f"Celdas {g_start+1}-{g_end}"
            use_voltage = chart_type in ("eoc_eod_time", "eoc_eod_cycle")
            field_key = "voltage" if use_voltage else "soc"
            y_label = "mV" if use_voltage else "%"
            use_time = chart_type in ("eoc_eod_time", "eoc_soc_time")

            # Build shared X from unique event x-values
            all_events = []
            for cycle_i, t_ev in enumerate(eoc_times):
                xv = t_ev if use_time else cycle_i
                all_events.append(("eoc", cycle_i, t_ev, xv))
            for cycle_i, t_ev in enumerate(eod_times):
                xv = t_ev if use_time else cycle_i
                all_events.append(("eod", cycle_i, t_ev, xv))
            all_events.sort(key=lambda e: e[3])
            shared_x_set: list[float] = sorted(set(e[3] for e in all_events))
            if not shared_x_set:
                return "{}"
            xpos = {v: i for i, v in enumerate(shared_x_set)}
            n_x = len(shared_x_set)

            series = []; all_eoc_xy = []; all_eod_xy = []
            for ci in range(g_start, min(g_end, 24)):
                cell_data = cells[ci].get(field_key, [])
                if not cell_data:
                    continue
                eoc_y = [nan] * n_x; eod_y = [nan] * n_x
                has_eoc = False; has_eod = False
                for cycle_i, t_ev in enumerate(eoc_times):
                    bi = _find_nearest_bat_idx(t_ev)
                    if bi < len(cell_data):
                        v = cell_data[bi]
                        if v == v:
                            xv = t_ev if use_time else cycle_i
                            eoc_y[xpos[xv]] = v; has_eoc = True
                            all_eoc_xy.append((xv, v))
                for cycle_i, t_ev in enumerate(eod_times):
                    bi = _find_nearest_bat_idx(t_ev)
                    if bi < len(cell_data):
                        v = cell_data[bi]
                        if v == v:
                            xv = t_ev if use_time else cycle_i
                            eod_y[xpos[xv]] = v; has_eod = True
                            all_eod_xy.append((xv, v))
                if has_eoc:
                    series.append({"y": eoc_y, "name": f"EOC C{ci+1}",
                                   "unit": y_label, "color": COLORS_24[ci % 24],
                                   "chartType": "scatter"})
                if has_eod:
                    series.append({"y": eod_y, "name": f"EOD C{ci+1}",
                                   "unit": y_label, "color": COLORS_24[(ci+12) % 24],
                                   "chartType": "scatter"})

            trend_lines = []
            eoc_xs = [p[0] for p in all_eoc_xy]
            eoc_ys = [p[1] for p in all_eoc_xy]
            eod_xs = [p[0] for p in all_eod_xy]
            eod_ys = [p[1] for p in all_eod_xy]
            if len(eoc_xs) >= 2:
                tl = _trend_line(eoc_xs, eoc_ys)
                if tl:
                    tl["color"] = "#ef4444"; tl["label"] = "EOC Trend"
                    trend_lines.append(tl)
            if len(eod_xs) >= 2:
                tl = _trend_line(eod_xs, eod_ys)
                if tl:
                    tl["color"] = "#3b82f6"; tl["label"] = "EOD Trend"
                    trend_lines.append(tl)

            suffix = "Tiempo" if use_time else "Ciclo"
            metric = "EOC & EOD" if use_voltage else "SOC (EOC/EOD)"
            title = f"{metric} vs {suffix} — {group_label}"
            return _pack(shared_x_set, series, title, y_label, trend_lines)

        # ── Balance Timeline ──
        if chart_type == "balance_timeline":
            hk_t = data["hk_times"]
            hk_b = data["hk_balance"]
            if not hk_t:
                return "{}"
            c2c_count = sum(1 for b in hk_b if b == 1)
            p2c_count = sum(1 for b in hk_b if b == 2)
            total = len(hk_b)
            xs, ys = _downsample_pair(hk_t, hk_b)
            series = [{"y": ys, "name": "Balance", "unit": "",
                        "color": "#06b6d4", "chartType": "step"}]
            status_labels = {"0": "Inactivo", "1": "C2C",
                             "2": "P2C", "3": "N/V"}
            summary = {
                "c2c_frames": c2c_count, "p2c_frames": p2c_count,
                "total_frames": total,
                "c2c_pct": round(c2c_count/total*100, 1) if total else 0,
                "p2c_pct": round(p2c_count/total*100, 1) if total else 0,
            }
            return _pack(xs, series, "Estado de Balanceo vs Tiempo", "",
                         status_labels=status_labels, summary=summary,
                         ymin_override=-0.5, ymax_override=3.5)

        # ── R0 (Internal Resistance) ──
        if chart_type in ("r0_time", "r0_cycles"):
            use_time = chart_type == "r0_time"

            if is_com15:
                # Firmware already provides filtered R0 (mΩ) per cell.
                return self._bms_per_cell_group_chart(
                    cells, times, "r0", "R0", "mΩ",
                    group, use_time, COLORS_24, _downsample_pair,
                    _trend_line, _pack, trend_color="#ef4444")

            from bisect import bisect_left as _bl
            use_time = chart_type == "r0_time"
            hk_t = data["hk_times"]
            hk_d = data["hk_domain"]

            # Domain transitions Charge(0)↔Discharge(1)
            transitions = []
            for i in range(1, len(hk_d)):
                d0, d1 = hk_d[i - 1], hk_d[i]
                if d0 in (0, 1) and d1 in (0, 1) and d0 != d1:
                    transitions.append(hk_t[i])

            if not transitions or group < 0:
                return "{}"

            g_start = group * 8
            g_end = min(g_start + 8, 24)
            group_label = f"Celdas {g_start + 1}-{g_end}"

            r0_per_cell: dict[int, list] = {ci: [] for ci in range(g_start, g_end)}
            r0_xs: list[float] = []
            cycle_n = 0

            for t_tr in transitions:
                pos = _bl(times, t_tr)
                bi = pos - 1 if pos > 0 else None
                ai = pos if pos < len(times) else None
                if bi is None or ai is None:
                    continue
                if abs(times[bi] - t_tr) > 60 or abs(times[ai] - t_tr) > 60:
                    continue

                any_ok = False
                cr0: dict[int, float] = {}
                for ci in range(g_start, g_end):
                    vb = cells[ci]["voltage"][bi]
                    va = cells[ci]["voltage"][ai]
                    ib = cells[ci]["current"][bi]
                    ia = cells[ci]["current"][ai]
                    if not (vb == vb and va == va and ib == ib and ia == ia):
                        cr0[ci] = nan; continue
                    dv = abs(va - vb)   # mV
                    di = abs(ia - ib)   # mA
                    if di < 1:
                        cr0[ci] = nan; continue
                    r0 = dv / di * 1000  # mΩ  (mV/mA = Ω → ×1000 = mΩ)
                    if r0 < 0.01 or r0 > 1000:
                        cr0[ci] = nan; continue
                    cr0[ci] = r0; any_ok = True

                if any_ok:
                    r0_xs.append(t_tr if use_time else cycle_n)
                    cycle_n += 1
                    for ci in range(g_start, g_end):
                        r0_per_cell[ci].append(cr0.get(ci, nan))

            if not r0_xs:
                return "{}"

            shared_x, _ = _downsample_pair(r0_xs, r0_xs)
            n_x = len(shared_x)
            series = []; all_xy: list[tuple] = []
            for ci in range(g_start, g_end):
                ys = r0_per_cell[ci]
                if not any(v == v for v in ys):
                    continue
                _, yd = _downsample_pair(ys, ys, n_x)
                series.append({"y": yd, "name": f"R0 C{ci + 1}",
                               "unit": "mΩ", "color": COLORS_24[ci],
                               "chartType": "scatter"})
                all_xy.extend((xv, yv) for xv, yv in zip(shared_x, yd)
                              if yv == yv)

            trend_lines = []
            if len(all_xy) >= 2:
                tl = _trend_line([p[0] for p in all_xy],
                                 [p[1] for p in all_xy])
                if tl:
                    tl["color"] = "#ef4444"; tl["label"] = "R0 Trend"
                    trend_lines.append(tl)

            suffix = "Tiempo" if use_time else "Ciclos"
            title = f"R0 vs {suffix} — {group_label}"
            return _pack(shared_x, series, title, "mΩ", trend_lines)

        # ── VOC (Open Circuit Voltage) ──
        if chart_type in ("voc_time", "voc_cycles"):
            from bisect import bisect_left as _bl
            use_time = chart_type == "voc_time"
            hk_t = data["hk_times"]
            hk_d = data["hk_domain"]

            if not hk_t or group < 0:
                return "{}"

            g_start = group * 8
            g_end = min(g_start + 8, 24)
            group_label = f"Celdas {g_start + 1}-{g_end}"

            # Find contiguous standby (Domain=2) periods; take V at end
            standby_ends: list[float] = []
            in_sb = False
            for i, d in enumerate(hk_d):
                if d == 2:
                    in_sb = True
                elif in_sb:
                    standby_ends.append(hk_t[i - 1])
                    in_sb = False
            if in_sb and hk_t:
                standby_ends.append(hk_t[-1])

            if not standby_ends:
                return "{}"

            voc_per_cell: dict[int, list] = {ci: [] for ci in range(g_start, g_end)}
            voc_xs: list[float] = []

            for pn, t_end in enumerate(standby_ends):
                pos = _bl(times, t_end)
                cands = []
                if pos > 0:
                    cands.append(pos - 1)
                if pos < len(times):
                    cands.append(pos)
                if not cands:
                    continue
                best_i = min(cands, key=lambda ii: abs(times[ii] - t_end))
                if abs(times[best_i] - t_end) > 120:
                    continue

                any_ok = False
                cv: dict[int, float] = {}
                for ci in range(g_start, g_end):
                    v = cells[ci]["voltage"][best_i]
                    if v == v and v > 0:
                        cv[ci] = v; any_ok = True
                    else:
                        cv[ci] = nan

                if any_ok:
                    voc_xs.append(t_end if use_time else pn)
                    for ci in range(g_start, g_end):
                        voc_per_cell[ci].append(cv.get(ci, nan))

            if not voc_xs:
                return "{}"

            shared_x, _ = _downsample_pair(voc_xs, voc_xs)
            n_x = len(shared_x)
            series = []; all_xy = []
            for ci in range(g_start, g_end):
                ys = voc_per_cell[ci]
                if not any(v == v for v in ys):
                    continue
                _, yd = _downsample_pair(ys, ys, n_x)
                series.append({"y": yd, "name": f"VOC C{ci + 1}",
                               "unit": "mV", "color": COLORS_24[ci],
                               "chartType": "scatter"})
                all_xy.extend((xv, yv) for xv, yv in zip(shared_x, yd)
                              if yv == yv)

            trend_lines = []
            if len(all_xy) >= 2:
                tl = _trend_line([p[0] for p in all_xy],
                                 [p[1] for p in all_xy])
                if tl:
                    tl["color"] = "#22c55e"; tl["label"] = "VOC Trend"
                    trend_lines.append(tl)

            suffix = "Tiempo" if use_time else "Ciclos"
            title = f"VOC vs {suffix} — {group_label}"
            return _pack(shared_x, series, title, "mV", trend_lines)

        # ── Q (Discharge Capacity) ──
        if chart_type in ("q_time", "q_cycles"):
            use_time = chart_type == "q_time"

            if is_com15:
                # Firmware-reported Q per cell (direct value).
                return self._bms_per_cell_group_chart(
                    cells, times, "q_cell", "Q", "",
                    group, use_time, COLORS_24, _downsample_pair,
                    _trend_line, _pack, trend_color="#8b5cf6")

            from bisect import bisect_left as _bl, bisect_right as _br
            use_time = chart_type == "q_time"
            hk_t = data["hk_times"]
            hk_d = data["hk_domain"]

            if not hk_t or group < 0:
                return "{}"

            g_start = group * 8
            g_end = min(g_start + 8, 24)
            group_label = f"Celdas {g_start + 1}-{g_end}"

            # Find contiguous discharge (Domain=1) periods
            dis_periods: list[tuple[float, float]] = []
            in_dis = False
            ds = 0.0
            for i, d in enumerate(hk_d):
                if d == 1 and not in_dis:
                    ds = hk_t[i]; in_dis = True
                elif d != 1 and in_dis:
                    dis_periods.append((ds, hk_t[i - 1]))
                    in_dis = False
            if in_dis and hk_t:
                dis_periods.append((ds, hk_t[-1]))

            if not dis_periods:
                return "{}"

            q_per_cell: dict[int, list] = {ci: [] for ci in range(g_start, g_end)}
            q_xs: list[float] = []

            for cyc, (t_s, t_e) in enumerate(dis_periods):
                i_s = _bl(times, t_s)
                i_e = _br(times, t_e)
                if i_e - i_s < 2:
                    continue
                any_ok = False
                cq: dict[int, float] = {}
                for ci in range(g_start, g_end):
                    curr = cells[ci]["current"]
                    q_mah = 0.0
                    for k in range(i_s, min(i_e - 1, len(curr) - 1)):
                        iv = curr[k]; iv2 = curr[k + 1]
                        if not (iv == iv and iv2 == iv2):
                            continue
                        dt_s = times[k + 1] - times[k]
                        if dt_s <= 0:
                            continue
                        q_mah += (abs(iv) + abs(iv2)) / 2 * dt_s / 3600
                    if q_mah > 0:
                        cq[ci] = q_mah; any_ok = True
                    else:
                        cq[ci] = nan
                if any_ok:
                    q_xs.append(t_e if use_time else cyc)
                    for ci in range(g_start, g_end):
                        q_per_cell[ci].append(cq.get(ci, nan))

            if not q_xs:
                return "{}"

            shared_x, _ = _downsample_pair(q_xs, q_xs)
            n_x = len(shared_x)
            series = []
            for ci in range(g_start, g_end):
                ys = q_per_cell[ci]
                if not any(v == v for v in ys):
                    continue
                _, yd = _downsample_pair(ys, ys, n_x)
                series.append({"y": yd, "name": f"Q C{ci + 1}",
                               "unit": "mAh", "color": COLORS_24[ci],
                               "chartType": "scatter"})

            suffix = "Tiempo" if use_time else "Ciclos"
            title = f"Capacidad (Q) vs {suffix} — {group_label}"
            return _pack(shared_x, series, title, "mAh")

        # ── Filtered R (mΩ) — COM15 only ──
        if chart_type in ("r_time", "r_cycles"):
            if not is_com15:
                return "{}"
            return self._bms_per_cell_group_chart(
                cells, times, "r_mohm", "R", "mΩ",
                group, chart_type == "r_time", COLORS_24,
                _downsample_pair, _trend_line, _pack,
                trend_color="#f59e0b")

        # ── Filtered C (mF) — COM15 only ──
        if chart_type in ("c_time", "c_cycles"):
            if not is_com15:
                return "{}"
            return self._bms_per_cell_group_chart(
                cells, times, "c_mf", "C", "mF",
                group, chart_type == "c_time", COLORS_24,
                _downsample_pair, _trend_line, _pack,
                trend_color="#3b82f6")

        # ── C2C / P2C histograms per cell — COM15 only ──
        if chart_type in ("c2c_hist", "p2c_hist"):
            if not is_com15:
                return "{}"
            events = (data.get("c2c_events") if chart_type == "c2c_hist"
                      else data.get("p2c_events")) or []
            if not events:
                return "{}"
            n_cells = 24
            inj_counts = [0] * n_cells
            sink_counts = [0] * n_cells
            for ev in events:
                ci = ev.get("cell_inj", 0) - 1
                if 0 <= ci < n_cells:
                    inj_counts[ci] += 1
                cs = ev.get("cell_sink", 0) - 1
                if 0 <= cs < n_cells:
                    sink_counts[cs] += 1
            xs = [i + 1 for i in range(n_cells)]
            series = [{"y": inj_counts, "name": "Injected",
                       "unit": "", "color": "#ef4444",
                       "chartType": "bar"}]
            if chart_type == "c2c_hist":
                series.append({"y": sink_counts, "name": "Sink",
                               "unit": "", "color": "#3b82f6",
                               "chartType": "bar"})
            title = (f"Histograma {'C2C' if chart_type == 'c2c_hist' else 'P2C'}"
                     f" por celda — total {len(events)} eventos")
            summary = {"total_events": len(events)}
            return _pack(xs, series, title, "", summary=summary,
                         ymin_override=0)

        return "{}"

    # Helper: build per-cell group chart from a pre-computed cell key.
    def _bms_per_cell_group_chart(self, cells, times, key, label, unit,
                                  group, use_time, colors, downsample_pair,
                                  trend_line, pack_fn, trend_color="#ef4444"):
        nan = float("nan")
        if group < 0:
            return "{}"
        g_start = group * 8
        g_end = min(g_start + 8, 24)
        group_label = f"Celdas {g_start + 1}-{g_end}"

        # Collect x,y per cell filtering NaN points
        cell_xy: dict[int, tuple[list, list]] = {}
        idx_with_data: set[int] = set()
        for ci in range(g_start, g_end):
            ys = cells[ci].get(key, [])
            if not ys:
                continue
            xs_c: list = []
            ys_c: list = []
            for i, v in enumerate(ys):
                if v == v and i < len(times):
                    xs_c.append(times[i] if use_time else i)
                    ys_c.append(v)
                    idx_with_data.add(i)
            if ys_c:
                cell_xy[ci] = (xs_c, ys_c)
        if not cell_xy:
            return "{}"

        valid_idx = sorted(idx_with_data)
        idx_pos = {idx: pos for pos, idx in enumerate(valid_idx)}
        if use_time:
            shared_x = [times[i] for i in valid_idx if i < len(times)]
        else:
            shared_x = list(range(len(valid_idx)))

        shared_x, _ = downsample_pair(shared_x, shared_x)
        n_shared = len(shared_x)

        series = []
        all_xy = []
        for ci in range(g_start, g_end):
            ys_full = cells[ci].get(key, [])
            if not ys_full:
                continue
            y_arr = [nan] * len(valid_idx)
            has_any = False
            for i, v in enumerate(ys_full):
                if v == v and i in idx_pos:
                    y_arr[idx_pos[i]] = v
                    has_any = True
            if not has_any:
                continue
            _, yd = downsample_pair(y_arr, y_arr, n_shared)
            series.append({"y": yd, "name": f"{label} C{ci + 1}",
                           "unit": unit, "color": colors[ci],
                           "chartType": "scatter"})
            all_xy.extend((xv, yv) for xv, yv in zip(shared_x, yd)
                          if yv == yv)

        trend_lines = []
        if len(all_xy) >= 2:
            tl = trend_line([p[0] for p in all_xy],
                            [p[1] for p in all_xy])
            if tl:
                tl["color"] = trend_color
                tl["label"] = f"{label} Trend"
                trend_lines.append(tl)

        suffix = "Tiempo" if use_time else "Ciclos"
        title = f"{label} vs {suffix} — {group_label}"
        return pack_fn(shared_x, series, title, unit, trend_lines)
