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

    # ── 1553 Bus Monitor Log Support ──

    def _is_1553_log(self, filepath: str) -> bool:
        """Check if a file is a CoPilot 1553 Bus Monitor export."""
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                first_line = f.readline().strip()
                return first_line.startswith("CoPilot -- Formatted Monitor Record Export")
        except Exception:
            return False

    def _get_1553_columns(self, filepath: str):
        """Return selectable data word columns for a 1553 log.
        Reads a sample record to determine how many data words exist."""
        try:
            with open(filepath, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if line.startswith("0x"):
                        words = line.split()
                        cols = []
                        for i in range(len(words)):
                            cols.append({"index": i, "name": f"Word {i}", "unit": "hex"})
                        return cols
        except Exception:
            pass
        return []

    def _parse_1553_timestamp(self, ts_str: str) -> float:
        """Parse 1553 timestamp like 'DDD:HH:MM:SS,microseconds' to total seconds.
        Example: '001:00:14:34,255686' → 87274.255686"""
        ts_str = ts_str.strip()
        # Split 'DDD:HH:MM:SS,microseconds'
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

    def _load_1553_data(self, filepath: str, columns):
        """Parse a CoPilot 1553 Bus Monitor export.
        columns: list of data word indices (0-based).
        Returns {x, y, series, error}."""
        if isinstance(columns, int):
            columns = [columns]

        x_data = []
        series_data = [[] for _ in columns]
        t0 = None
        current_time = None

        try:
            with open(filepath, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    # Parse timestamp line: '  T=000:00:00:01,510266'
                    if line.startswith("T="):
                        current_time = self._parse_1553_timestamp(line[2:])
                        continue
                    # Parse data words line: '0xFF08  0x0000  0x0001  ...'
                    if line.startswith("0x"):
                        if current_time is None:
                            continue
                        words = line.split()
                        max_needed = max(columns)
                        if len(words) <= max_needed:
                            current_time = None
                            continue
                        values = []
                        skip = False
                        for c in columns:
                            try:
                                values.append(int(words[c], 16))
                            except (ValueError, IndexError):
                                skip = True
                                break
                        if skip:
                            current_time = None
                            continue
                        if t0 is None:
                            t0 = current_time
                        x_data.append(current_time - t0)
                        for si, v in enumerate(values):
                            series_data[si].append(v)
                        current_time = None

            series = []
            for si, c in enumerate(columns):
                series.append({"y": series_data[si], "name": f"Word {c}", "unit": "hex"})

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
        current_rec = {}
        try:
            with open(log_file, "r", encoding="utf-8") as f:
                for line in f:
                    raw = line.rstrip()
                    stripped = raw.strip()
                    if stripped.startswith("Record:"):
                        if current_rec.get("num") is not None:
                            records.append(current_rec)
                        current_rec = {"num": int(stripped.split(":")[1].strip())}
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
                    elif stripped.startswith("0x"):
                        current_rec["words"] = stripped.split()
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

        # Data word value ranges
        word_count = len(records[0].get("words", []))
        word_ranges = []
        for wi in range(word_count):
            vals = set()
            for r in records:
                ws = r.get("words", [])
                if wi < len(ws):
                    vals.add(ws[wi])
            word_ranges.append({"word": wi, "unique": len(vals), "values": sorted(vals)[:10]})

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
            "word_count": word_count,
            "word_ranges": word_ranges,
        }

        # ── Changes (where data words differ from previous) ──
        changes = []
        prev_words = None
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
                changes.append({
                    "record": r.get("num", 0),
                    "time": round(t, 3),
                    "time_str": self._format_seconds(t),
                    "msg": r.get("msg", ""),
                    "diffs": diffs,
                    "words": words,
                })
            prev_words = words

        # Cache records for table pagination
        self._1553_cache = {"graph_id": graph_id, "records": records, "t0": t0}

        return {
            "stats": stats,
            "changes": changes[:500],  # limit to avoid huge QML payload
            "total_changes": len(changes),
            "total_records": total,
            "error": ""
        }

    @Slot(str, int, int, result="QVariantList")
    def get1553TablePage(self, graph_id: str, page: int, page_size: int = 100):
        """Return a page of table data for the 1553 log viewer."""
        cache = getattr(self, "_1553_cache", None)
        if not cache or cache.get("graph_id") != graph_id:
            # Re-analyze to build cache
            self.analyze1553(graph_id)
            cache = getattr(self, "_1553_cache", None)
            if not cache:
                return []

        records = cache["records"]
        t0 = cache["t0"]
        start = page * page_size
        end = min(start + page_size, len(records))
        rows = []
        for r in records[start:end]:
            t = r.get("time", 0) - t0
            rows.append({
                "record": r.get("num", 0),
                "time_str": self._format_seconds(t),
                "dt_str": f"{r.get('dt', 0):.6f}",
                "msg": r.get("msg", ""),
                "bus": r.get("bus", ""),
                "rt": r.get("rt", ""),
                "warn": r.get("warn", "n/a"),
                "error": r.get("error", "n/a"),
                "words": " ".join(r.get("words", [])),
            })
        return rows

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

        # 1553 mode: x=seconds, y=hex integer
        if fmt == "1553" or ((columns or column >= 0) and self._is_1553_log(log_file)):
            return {"x_unit": "s", "y_unit": "hex"}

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
