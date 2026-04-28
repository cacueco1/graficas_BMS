# -*- coding: utf-8 -*-
"""
BMS Manager - Handles BMS-specific data acquisition, SQLite persistence,
and analytical queries for COM14/COM15 MobaXterm logs.
"""

import os
import re
import sqlite3
import shutil
from datetime import datetime
from PySide6.QtCore import QObject, Signal, Slot, QSettings


_SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS reports (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT UNIQUE NOT NULL,
    com_type TEXT NOT NULL,
    processed_at TEXT NOT NULL,
    t_start TEXT,
    t_end TEXT,
    sample_count INTEGER
);

CREATE TABLE IF NOT EXISTS balance_c2c (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    report_id INTEGER REFERENCES reports(id),
    date TEXT, hour TEXT,
    cell_id_inj INTEGER, v_injected_mv REAL,
    cell_id_sink INTEGER, v_sinked_mv REAL,
    v_diff_mv REAL,
    hour_balancing TEXT, balancing_status TEXT,
    i_pack_ma REAL
);

CREATE TABLE IF NOT EXISTS balance_p2c (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    report_id INTEGER REFERENCES reports(id),
    date TEXT, hour TEXT,
    cell_id_inj INTEGER, v_injected_mv REAL,
    hour_balancing TEXT, balancing_status TEXT,
    i_pack_ma REAL
);

CREATE TABLE IF NOT EXISTS cell_params (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    report_id INTEGER REFERENCES reports(id),
    date TEXT, hour TEXT,
    cell_id INTEGER,
    raw_r0_mohm REAL, filtered_r0_mohm REAL,
    raw_r_mohm REAL, filtered_r_mohm REAL,
    raw_c_mf REAL, filtered_c_mf REAL,
    raw_soh_r_pct REAL, r_bol REAL,
    filtered_soh_r_pct REAL, filtered_soh_c_pct REAL,
    battery_soh_r_pct REAL, battery_soh_c_pct REAL
);

CREATE TABLE IF NOT EXISTS recalibration (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    report_id INTEGER REFERENCES reports(id),
    date TEXT, hour TEXT,
    cell_id INTEGER,
    v_cell_mv REAL, vt_estim_mv REAL,
    recalibrated_soc_pct REAL, initial_soc_pct REAL
);

CREATE TABLE IF NOT EXISTS soh (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    report_id INTEGER REFERENCES reports(id),
    date TEXT, hour TEXT,
    cell_id INTEGER,
    q_bol_c REAL, calc_raw_q_c REAL, filtered_q_c REAL,
    initial_soc_pct REAL, final_soc_pct REAL,
    counted_coulombs REAL,
    calc_raw_soh_c_pct REAL, filtered_soh_c_pct REAL,
    measured_v_mv REAL, estimated_vt_mv REAL,
    calc_voc_mv REAL, calc_raw_q_c_v0 REAL,
    initial_v0_mv REAL, final_estimated_v0_mv REAL
);

CREATE TABLE IF NOT EXISTS q_sram (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    report_id INTEGER REFERENCES reports(id),
    date TEXT, hour TEXT,
    cell_id INTEGER, q REAL
);

CREATE TABLE IF NOT EXISTS step_current (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    report_id INTEGER REFERENCES reports(id),
    date TEXT, hour TEXT,
    cell_id INTEGER, voltage_mv REAL, current_ma REAL
);

CREATE TABLE IF NOT EXISTS system_states (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    report_id INTEGER REFERENCES reports(id),
    date TEXT, hour TEXT,
    event_type TEXT,
    value TEXT
);
"""


class BmsManager(QObject):

    @Slot(result="QVariantList")
    def queryAcquisitionPeriods(self):
        """Detect acquisition periods (continuous data blocks) in cell_params.
        Returns list of dicts: {start, end, n_samples, duration_s}
        A new period starts if gap > 5 min (300 s) between samples.
        """
        if not self._conn:
            return []
        try:
            cur = self._conn.execute(
                "SELECT date, hour FROM cell_params ORDER BY date, hour"
            )
            from datetime import datetime
            times = []
            for date, hour in cur.fetchall():
                try:
                    dt = datetime.strptime(f"{date} {hour}", "%Y-%m-%d %H:%M:%S")
                    times.append(dt)
                except Exception:
                    continue
            if not times:
                return []
            periods = []
            gap_s = 300  # 5 min
            start = times[0]
            last = times[0]
            n = 1
            for t in times[1:]:
                dt = (t - last).total_seconds()
                if dt > gap_s:
                    periods.append({
                        "start": start.strftime("%Y-%m-%d %H:%M:%S"),
                        "end": last.strftime("%Y-%m-%d %H:%M:%S"),
                        "n_samples": n,
                        "duration_s": (last - start).total_seconds()
                    })
                    start = t
                    n = 1
                else:
                    n += 1
                last = t
            # Add last period
            periods.append({
                "start": start.strftime("%Y-%m-%d %H:%M:%S"),
                "end": last.strftime("%Y-%m-%d %H:%M:%S"),
                "n_samples": n,
                "duration_s": (last - start).total_seconds()
            })
            return periods
        except Exception as e:
            return []

    parseStarted = Signal()
    parseProgress = Signal(str)       # status message
    parseFinished = Signal(int, str)  # rows_inserted, error
    dbChanged = Signal()
    # Long-running prep progress (openDatabase migration + backfill).
    # message: human-readable status, percent: 0..100 (-1 = indeterminate)
    loadingProgress = Signal(str, float)
    loadingFinished = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._conn = None
        self._db_path = ""

    # ── Database lifecycle ──

    @Slot(str)
    def openDatabase(self, db_path: str):
        """Open or create BMS database at the given path."""
        from PySide6.QtCore import QCoreApplication
        self._emit_progress("Cerrando base anterior…", 2.0)
        self.closeDatabase()
        self._db_path = db_path
        os.makedirs(os.path.dirname(db_path) or ".", exist_ok=True)
        self._emit_progress("Abriendo bms_data.db…", 6.0)
        self._conn = sqlite3.connect(db_path)
        self._conn.execute("PRAGMA journal_mode=WAL")
        self._conn.execute("PRAGMA foreign_keys=ON")
        self._emit_progress("Aplicando esquema…", 12.0)
        self._conn.executescript(_SCHEMA_SQL)
        # Migration: add filtered_soh_c_pct for databases created before this column existed
        try:
            self._conn.execute("ALTER TABLE cell_params ADD COLUMN filtered_soh_c_pct REAL")
        except Exception:
            pass
        # Migration: add per-report time range + sample count (legacy DBs)
        for col, ctype in (("t_start", "TEXT"),
                           ("t_end", "TEXT"),
                           ("sample_count", "INTEGER")):
            try:
                self._conn.execute(
                    f"ALTER TABLE reports ADD COLUMN {col} {ctype}")
            except Exception:
                pass
        self._conn.commit()
        self._emit_progress("Comprobando rangos temporales…", 18.0)
        # Backfill missing time ranges for legacy reports
        try:
            self._backfill_report_ranges()
        except Exception:
            pass
        self._emit_progress("Base de datos lista", 100.0)
        self.loadingFinished.emit()
        QCoreApplication.processEvents()

    def _emit_progress(self, message: str, percent: float):
        """Emit progress and let the GUI thread repaint between steps."""
        try:
            from PySide6.QtCore import QCoreApplication
            self.loadingProgress.emit(message, float(percent))
            QCoreApplication.processEvents()
        except Exception:
            pass

    @Slot()
    def closeDatabase(self):
        if self._conn:
            self._conn.close()
            self._conn = None

    @Slot(str)
    def backupDatabase(self, backup_path: str):
        if self._db_path and os.path.exists(self._db_path):
            os.makedirs(os.path.dirname(backup_path) or ".", exist_ok=True)
            shutil.copy2(self._db_path, backup_path)

    @Slot(result=bool)
    def isOpen(self) -> bool:
        return self._conn is not None

    @Slot(result=str)
    def dbPath(self) -> str:
        return self._db_path

    # ── Recently used folder (persistent via QSettings) ────────────────

    def _settings(self) -> QSettings:
        return QSettings("GRAPS_LOGS_BMS", "graficas")

    @Slot(result=str)
    def lastFolder(self) -> str:
        """Return the last folder analysed in COM15 standalone mode, or ''."""
        try:
            val = self._settings().value("bms/last_folder", "")
            return str(val) if val else ""
        except Exception:
            return ""

    @Slot(str)
    def setLastFolder(self, folder_path: str):
        """Persist the last folder used for COM15 standalone analysis."""
        try:
            normalized = (folder_path or "").replace("\\", "/")
            self._settings().setValue("bms/last_folder", normalized)
        except Exception:
            pass

    @Slot(str, result="QVariantMap")
    def inspectFolderDb(self, folder_path: str):
        """Inspect a folder for ``bms_data.db`` without opening it persistently.

        Returns metadata used by the standalone entry popup:
            {
              folder, db_path, db_exists,
              reports_count, com14_count, com15_count, external_count,
              last_processed,
              candidate_logs, candidates_unprocessed,
              error
            }
        """
        info = {
            "folder": (folder_path or "").replace("\\", "/"),
            "db_path": "",
            "db_exists": False,
            "reports_count": 0,
            "com14_count": 0,
            "com15_count": 0,
            "external_count": 0,
            "last_processed": "",
            "candidate_logs": 0,
            "candidates_unprocessed": 0,
            "error": "",
        }
        if not folder_path or not os.path.isdir(folder_path):
            info["error"] = "folder_not_found"
            return info

        db_path = os.path.join(folder_path, "bms_data.db").replace("\\", "/")
        info["db_path"] = db_path
        info["db_exists"] = os.path.isfile(db_path)

        if info["db_exists"]:
            try:
                conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
                tables = {r[0] for r in conn.execute(
                    "SELECT name FROM sqlite_master WHERE type='table'")}
                if "reports" in tables:
                    cur = conn.execute(
                        "SELECT com_type, COUNT(*), MAX(processed_at) "
                        "FROM reports GROUP BY com_type")
                    last = ""
                    for com_type, count, max_ts in cur.fetchall():
                        if com_type == "com14":
                            info["com14_count"] = int(count or 0)
                        elif com_type == "com15":
                            info["com15_count"] = int(count or 0)
                        elif com_type == "external":
                            info["external_count"] = int(count or 0)
                        info["reports_count"] += int(count or 0)
                        if max_ts and max_ts > last:
                            last = max_ts
                    info["last_processed"] = last
                conn.close()
            except Exception as e:
                info["error"] = str(e)

        # Count candidate logs in folder (cheap: filename + extension only).
        try:
            exts = (".log", ".txt", ".raw")
            unprocessed = 0
            total = 0
            processed_names = set()
            if info["db_exists"] and not info["error"]:
                try:
                    conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
                    processed_names = {r[0] for r in conn.execute(
                        "SELECT name FROM reports")}
                    conn.close()
                except Exception:
                    processed_names = set()
            for name in os.listdir(folder_path):
                lower = name.lower()
                if not lower.endswith(exts):
                    continue
                if "com14" not in lower and "com15" not in lower:
                    continue
                total += 1
                if name not in processed_names:
                    unprocessed += 1
            info["candidate_logs"] = total
            info["candidates_unprocessed"] = unprocessed
        except Exception:
            pass

        return info

    # ── Report listing & per-signal queries (Phase 2) ─────────────────

    @Slot(result="QVariantList")
    def listReports(self):
        """Return all reports in the open DB ordered by t_start (or processed_at).

        Each item: {id, name, com_type, processed_at, t_start, t_end,
                    sample_count, has_range}
        """
        if not self._conn:
            return []
        out = []
        try:
            cur = self._conn.execute(
                "SELECT id, name, com_type, processed_at, "
                "t_start, t_end, sample_count "
                "FROM reports "
                "ORDER BY COALESCE(t_start, processed_at), id"
            )
            for rid, name, com_type, processed_at, t_start, t_end, samples in cur.fetchall():
                out.append({
                    "id": int(rid),
                    "name": name or "",
                    "com_type": com_type or "",
                    "processed_at": processed_at or "",
                    "t_start": t_start or "",
                    "t_end": t_end or "",
                    "sample_count": int(samples or 0),
                    "has_range": bool(t_start and t_end),
                })
        except Exception:
            return []
        return out

    # Mapping from public signal_key → (table, value_columns, requires_cell)
    # value_columns is a list of (alias, sql_expr)
    _SIGNAL_DEFS = {
        # Battery-level SOH (no cell filter)
        "soh_r_battery": ("cell_params",
                          [("soh_r", "battery_soh_r_pct")], False),
        "soh_c_battery": ("cell_params",
                          [("soh_c", "battery_soh_c_pct")], False),
        # Per-cell filtered values (need cell filter)
        "filt_soh_r":    ("cell_params",
                          [("soh_r", "filtered_soh_r_pct")], True),
        "filt_soh_c":    ("cell_params",
                          [("soh_c", "filtered_soh_c_pct")], True),
        "filt_r0":       ("cell_params",
                          [("r0", "filtered_r0_mohm")], True),
        "filt_r":        ("cell_params",
                          [("r", "filtered_r_mohm")], True),
        "filt_c":        ("cell_params",
                          [("c", "filtered_c_mf")], True),
        # Recalibration
        "recal_v_cell":  ("recalibration",
                          [("v_cell", "v_cell_mv")], True),
        "recal_v_estim": ("recalibration",
                          [("vt_estim", "vt_estim_mv")], True),
        "recal_soc_init":("recalibration",
                          [("soc_init", "initial_soc_pct")], True),
        "recal_soc_new": ("recalibration",
                          [("soc_recal", "recalibrated_soc_pct")], True),
        # SOH cycles
        "soh_q_filtered":("soh", [("q_filt", "filtered_q_c")], True),
        "soh_q_raw":     ("soh", [("q_raw", "calc_raw_q_c")], True),
        "soh_voc":       ("soh", [("voc", "calc_voc_mv")], True),
        # Q on SRAM
        "q_sram":        ("q_sram", [("q", "q")], True),
        # Step current (COM14)
        "step_voltage":  ("step_current", [("v", "voltage_mv")], True),
        "step_current":  ("step_current", [("i", "current_ma")], True),
    }

    @Slot(result="QVariantList")
    def listSignalKeys(self):
        """Expose the catalog of supported signal keys for the UI to build
        its checkboxes/presets."""
        return [
            {"key": k, "table": v[0],
             "requires_cell": bool(v[2])}
            for k, v in self._SIGNAL_DEFS.items()
        ]

    def _parse_cell_filter(self, cell_filter: str):
        """Translate a textual cell selector into a list of cell IDs.

        Accepted forms (case-insensitive):
          - ""          → all cells (no filter)
          - "all"       → all cells
          - "1-8" / "9-16" / "17-24"  → inclusive range
          - "1,5,10"    → explicit list
          - "1"         → single cell
        Returns ``None`` for "no filter" or a list of ints otherwise.
        """
        if not cell_filter:
            return None
        s = str(cell_filter).strip().lower()
        if not s or s == "all":
            return None
        if "-" in s:
            try:
                lo, hi = s.split("-", 1)
                return list(range(int(lo), int(hi) + 1))
            except ValueError:
                return None
        out = []
        for token in s.split(","):
            token = token.strip()
            if not token:
                continue
            try:
                out.append(int(token))
            except ValueError:
                continue
        return out or None

    @Slot(str, str, str, result="QVariantMap")
    def queryComSignal(self, signal_key: str, report_ids_json: str = "",
                        cell_filter: str = ""):
        """Generic per-signal time-series query, restricted to a list of
        report ids and optionally a cell selection.

        Args:
          signal_key: one of ``_SIGNAL_DEFS`` keys (see ``listSignalKeys``).
          report_ids_json: JSON-encoded list of integer report ids. ``""`` or
              ``"[]"`` means "all reports".
          cell_filter: see ``_parse_cell_filter``.

        Returns dict::
            {
              "signal": signal_key,
              "table": <source table>,
              "series": [
                {"cell_id": int, "t": ["YYYY-MM-DD HH:MM:SS", ...],
                 "values": {alias: [float, ...]}, "report_ids": [int, ...]}
              ],
              "reports": [{"id": int, "t_start": str, "t_end": str}, ...],
              "error": str
            }
        """
        import json
        result = {"signal": signal_key, "table": "", "series": [],
                   "reports": [], "error": ""}
        if not self._conn:
            result["error"] = "Database not open"
            return result
        spec = self._SIGNAL_DEFS.get(signal_key)
        if not spec:
            result["error"] = f"unknown signal '{signal_key}'"
            return result
        table, columns, requires_cell = spec
        result["table"] = table

        # Parse report ids
        report_ids = []
        try:
            if report_ids_json:
                report_ids = [int(x) for x in json.loads(report_ids_json) or []]
        except Exception:
            result["error"] = "invalid report_ids_json"
            return result

        cells = self._parse_cell_filter(cell_filter)

        # Build SQL
        col_exprs = ", ".join(expr for _, expr in columns)
        select = (f"SELECT report_id, cell_id, date, hour, {col_exprs} "
                  if requires_cell
                  else f"SELECT report_id, NULL AS cell_id, date, hour, {col_exprs} ")
        sql = select + f"FROM {table} WHERE 1=1"
        args = []
        if report_ids:
            placeholders = ",".join("?" for _ in report_ids)
            sql += f" AND report_id IN ({placeholders})"
            args.extend(report_ids)
        if requires_cell and cells is not None:
            placeholders = ",".join("?" for _ in cells)
            sql += f" AND cell_id IN ({placeholders})"
            args.extend(cells)
        sql += " ORDER BY date, hour, report_id"
        if requires_cell:
            sql += ", cell_id"

        try:
            rows = self._conn.execute(sql, args).fetchall()
        except Exception as e:
            result["error"] = str(e)
            return result

        # Group by cell_id
        groups = {}
        for row in rows:
            rid, cid, date, hour, *vals = row
            ts = f"{date or ''} {hour or ''}".strip()
            cid_key = int(cid) if cid is not None else 0
            g = groups.setdefault(cid_key, {
                "cell_id": cid_key,
                "t": [],
                "values": {alias: [] for alias, _ in columns},
                "report_ids": [],
            })
            g["t"].append(ts)
            g["report_ids"].append(int(rid))
            for (alias, _), v in zip(columns, vals):
                g["values"][alias].append(
                    float(v) if v is not None else float("nan"))

        result["series"] = [groups[k] for k in sorted(groups.keys())]

        # Report metadata for the requested ids
        if report_ids:
            placeholders = ",".join("?" for _ in report_ids)
            try:
                meta_rows = self._conn.execute(
                    "SELECT id, name, com_type, t_start, t_end, sample_count "
                    f"FROM reports WHERE id IN ({placeholders}) "
                    "ORDER BY COALESCE(t_start, processed_at)",
                    report_ids,
                ).fetchall()
                result["reports"] = [
                    {"id": int(r[0]), "name": r[1] or "",
                     "com_type": r[2] or "",
                     "t_start": r[3] or "", "t_end": r[4] or "",
                     "sample_count": int(r[5] or 0)}
                    for r in meta_rows
                ]
            except Exception:
                pass

        return result

    # ── External DB detection / import ─────────────────────────────────

    @Slot(str, result="QVariantList")
    def findDatabases(self, folder_path: str):
        """Return all .db files in *folder_path* with classification info."""
        result = []
        try:
            for name in sorted(os.listdir(folder_path)):
                if not name.lower().endswith(".db"):
                    continue
                full_path = os.path.join(folder_path, name)
                if not os.path.isfile(full_path):
                    continue
                info = self._inspect_database(full_path)
                info["name"] = name
                info["path"] = full_path.replace("\\", "/")
                result.append(info)
        except Exception:
            return []
        return result

    def _inspect_database(self, path: str) -> dict:
        """Classify a SQLite file as native/foreign/unknown and collect metadata."""
        info = {"kind": "unknown", "tables": [], "row_count": 0,
                "min_date": "", "max_date": "", "error": ""}
        try:
            conn = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
            tables = {r[0] for r in conn.execute(
                "SELECT name FROM sqlite_master WHERE type='table'")}
            info["tables"] = sorted(tables)

            # Native: our own schema (balance_c2c + cell_params)
            if {"balance_c2c", "cell_params", "soh"} <= tables:
                info["kind"] = "native"
            # Foreign: companion schema (balance + cell_parame + soh)
            elif {"balance", "cell_parame", "soh"} <= tables:
                info["kind"] = "foreign"

            total = 0
            min_d, max_d = None, None
            for t in ("soh", "cell_params", "cell_parame",
                      "balance_c2c", "balance", "q_sram", "step_current"):
                if t not in tables:
                    continue
                try:
                    total += conn.execute(f"SELECT COUNT(*) FROM {t}").fetchone()[0]
                    date_col = "date" if info["kind"] == "native" else "Date"
                    mn = conn.execute(f"SELECT MIN({date_col}) FROM {t}").fetchone()[0]
                    mx = conn.execute(f"SELECT MAX({date_col}) FROM {t}").fetchone()[0]
                    if mn and (min_d is None or mn < min_d):
                        min_d = mn
                    if mx and (max_d is None or mx > max_d):
                        max_d = mx
                except Exception:
                    continue
            info["row_count"] = total
            info["min_date"] = min_d or ""
            info["max_date"] = max_d or ""
            conn.close()
        except Exception as e:
            info["error"] = str(e)
        return info

    # Column mappings from foreign → native tables
    _FOREIGN_MAP = {
        "balance_c2c": {
            "src_table": "balance",
            "cols": [
                ("date",              "Date"),
                ("hour",              "Hour"),
                ("cell_id_inj",       "Cell_id_inj"),
                ("v_injected_mv",     "V_injected_mV"),
                ("cell_id_sink",      "Cell_id_sink"),
                ("v_sinked_mv",       "V_Sinked_mV"),
                ("v_diff_mv",         "V_sink_sub_V_inj_mV"),
                ("hour_balancing",    "Hour_balancing"),
                ("balancing_status",  "Balacing_status"),
                ("i_pack_ma",         "I_PACK_mA"),
            ],
        },
        "balance_p2c": {
            "src_table": "balance_p2c",
            "cols": [
                ("date",              "Date"),
                ("hour",              "Hour"),
                ("cell_id_inj",       "Cell_id_inj"),
                ("v_injected_mv",     "V_injected_mV"),
                ("hour_balancing",    "Hour_balancing"),
                ("balancing_status",  "Balacing_status"),
                ("i_pack_ma",         "I_PACK_mA"),
            ],
        },
        "cell_params": {
            "src_table": "cell_parame",
            "cols": [
                ("date",                 "Date"),
                ("hour",                 "Hour"),
                ("cell_id",              "Cell_ID"),
                ("raw_r0_mohm",          "Raw_Cell_R0_mOhm"),
                ("filtered_r0_mohm",     "Filtered_Cell_R0_mOhm"),
                ("raw_r_mohm",           "Raw_Cell_R_mOhm"),
                ("filtered_r_mohm",      "Filtered_Cell_R_mOhm"),
                ("raw_c_mf",             "Raw_Cell_C_mF"),
                ("filtered_c_mf",        "Filtered_Cell_C_mF"),
                ("raw_soh_r_pct",        "Raw_Cell_SOH_R_percent"),
                ("r_bol",                "RBOL"),
                ("filtered_soh_r_pct",   "Filtered_Cell_SOH_R_percent"),
                ("battery_soh_r_pct",    "New_Battery_SOH_R_percent"),
                ("battery_soh_c_pct",    "New_Battery_SOH_C_percent"),
            ],
        },
        "recalibration": {
            "src_table": "recalibration",
            "cols": [
                ("date",                   "Date"),
                ("hour",                   "Hour"),
                ("cell_id",                "Cell_ID"),
                ("v_cell_mv",              "V_Cell_mV"),
                ("vt_estim_mv",            "Vt_Estim_mV"),
                ("recalibrated_soc_pct",   "Recalibrated_SOC_percent"),
                ("initial_soc_pct",        "Initial_SOC_percent"),
            ],
        },
        "soh": {
            "src_table": "soh",
            "cols": [
                ("date",                  "Date"),
                ("hour",                  "Hour"),
                ("cell_id",               "Cell_ID"),
                ("q_bol_c",               "Q_BOL_C"),
                ("calc_raw_q_c",          "Calculated_Raw_Q_C"),
                ("filtered_q_c",          "Filtered_Q_C"),
                ("initial_soc_pct",       "Initial_SOC_percent"),
                ("final_soc_pct",         "Final_SOC_percent"),
                ("counted_coulombs",      "Counted_Coulombs"),
                ("calc_raw_soh_c_pct",    "Calculated_Raw_SOH_C_percent"),
                ("filtered_soh_c_pct",    "Filtered_SOH_C_percent"),
                ("measured_v_mv",         "Measured_V_mV"),
                ("estimated_vt_mv",       "Estimated_Vt_mV"),
                ("calc_voc_mv",           "Calculated_VOC_mV"),
                ("calc_raw_q_c_v0",       "Calculated_Raw_Q_C_V0"),
                ("initial_v0_mv",         "Initial_V0_mV"),
                ("final_estimated_v0_mv", "Final_Estimated_V0_mV"),
            ],
        },
        "q_sram": {
            "src_table": "q_sram",
            "cols": [
                ("date",    "Date"),
                ("hour",    "Hour"),
                ("cell_id", "Cell_ID"),
                ("q",       "Q"),
            ],
        },
        "step_current": {
            "src_table": "step_current",
            "cols": [
                ("date",       "Date"),
                ("hour",       "Hour"),
                ("cell_id",    "Cell_ID"),
                ("voltage_mv", "Voltage_mV"),
                ("current_ma", "Current_mA"),
            ],
        },
    }

    @Slot(str, result="QVariantMap")
    def importForeignDatabase(self, external_path: str):
        """Copy all data from a companion-style SQLite DB into the currently
        open native DB. Returns a dict with per-table row counts + any error.
        The current DB **must** already be open (call openDatabase first)."""
        if not self._conn:
            return {"error": "La base de datos nativa no está abierta",
                    "imported": {}, "total": 0}

        try:
            src = sqlite3.connect(f"file:{external_path}?mode=ro", uri=True)
        except Exception as e:
            return {"error": f"No se pudo abrir la BD externa: {e}",
                    "imported": {}, "total": 0}

        imported = {}
        total = 0
        report_name = f"external:{os.path.basename(external_path)}"
        try:
            # Register a synthetic report so findCandidateLogs reports it.
            try:
                cur = self._conn.execute(
                    "INSERT INTO reports (name, com_type, processed_at) VALUES (?, ?, ?)",
                    (report_name, "external", datetime.now().isoformat()),
                )
                report_id = cur.lastrowid
            except sqlite3.IntegrityError:
                row = self._conn.execute(
                    "SELECT id FROM reports WHERE name = ?", (report_name,)).fetchone()
                report_id = row[0] if row else None

            for dest_table, spec in self._FOREIGN_MAP.items():
                src_table = spec["src_table"]
                try:
                    # Skip if source table missing
                    if not src.execute(
                        "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?",
                        (src_table,)).fetchone():
                        continue

                    src_cols = [c[1] for c in spec["cols"]]
                    dest_cols = ["report_id"] + [c[0] for c in spec["cols"]]
                    select_sql = f"SELECT {', '.join('\"'+c+'\"' for c in src_cols)} FROM {src_table}"
                    insert_sql = (f"INSERT INTO {dest_table} ({', '.join(dest_cols)}) "
                                  f"VALUES ({', '.join(['?'] * len(dest_cols))})")

                    count = 0
                    batch = []
                    for row in src.execute(select_sql):
                        batch.append((report_id, *row))
                        count += 1
                        if len(batch) >= 5000:
                            self._conn.executemany(insert_sql, batch)
                            batch.clear()
                    if batch:
                        self._conn.executemany(insert_sql, batch)
                    imported[dest_table] = count
                    total += count
                except Exception as e:
                    imported[dest_table] = f"ERR: {e}"

            self._conn.commit()
            # Persist time range for the synthetic external report
            if report_id:
                t_start, t_end, _ = self._compute_report_range_from_tables(
                    report_id, "external")
                self._update_report_range(report_id, t_start, t_end, total)
        finally:
            src.close()

        return {"error": "", "imported": imported, "total": total,
                "report_name": report_name}

    @Slot(str, result="QVariantList")
    def findCandidateLogs(self, folder_path: str):
        """Return COM14/COM15 candidate logs found in the given folder."""
        result = []
        exts = (".log", ".txt", ".raw")
        try:
            for name in sorted(os.listdir(folder_path)):
                if name.startswith("."):
                    continue
                full_path = os.path.join(folder_path, name)
                if not os.path.isfile(full_path):
                    continue
                lower_name = name.lower()
                if not lower_name.endswith(exts):
                    continue

                com_type = ""
                if "com15" in lower_name:
                    com_type = "com15"
                elif "com14" in lower_name:
                    com_type = "com14"
                else:
                    continue

                already_processed = False
                if self._conn:
                    already_processed = self._report_exists(name, com_type)

                result.append({
                    "name": name,
                    "path": full_path.replace("\\", "/"),
                    "com_type": com_type,
                    "processed": already_processed,
                })
        except Exception:
            return []
        return result

    # ── Report tracking ──

    def _report_exists(self, name: str, com_type: str) -> bool:
        cur = self._conn.execute(
            "SELECT 1 FROM reports WHERE name = ? AND com_type = ?",
            (name, com_type),
        )
        return cur.fetchone() is not None

    def _insert_report(self, name: str, com_type: str,
                        t_start: str = "", t_end: str = "",
                        sample_count: int = 0) -> int:
        cur = self._conn.execute(
            "INSERT INTO reports (name, com_type, processed_at, "
            "t_start, t_end, sample_count) VALUES (?, ?, ?, ?, ?, ?)",
            (name, com_type, datetime.now().isoformat(),
             t_start or None, t_end or None,
             int(sample_count) if sample_count else None),
        )
        self._conn.commit()
        return cur.lastrowid

    def _update_report_range(self, report_id: int, t_start: str = "",
                              t_end: str = "", sample_count: int = 0):
        """Patch a report row with time range + sample count (best effort)."""
        if not self._conn or not report_id:
            return
        try:
            self._conn.execute(
                "UPDATE reports SET t_start = COALESCE(?, t_start), "
                "t_end = COALESCE(?, t_end), "
                "sample_count = COALESCE(?, sample_count) "
                "WHERE id = ?",
                (t_start or None, t_end or None,
                 int(sample_count) if sample_count else None, report_id),
            )
            self._conn.commit()
        except Exception:
            pass

    # Tables (and column names) that carry per-row date/hour for each com_type
    _REPORT_RANGE_TABLES = {
        "com14": [("step_current", "date", "hour"),
                  ("system_states", "date", "hour")],
        "com15": [("cell_params", "date", "hour"),
                  ("balance_c2c", "date", "hour"),
                  ("balance_p2c", "date", "hour"),
                  ("recalibration", "date", "hour"),
                  ("soh", "date", "hour"),
                  ("q_sram", "date", "hour")],
        "external": [("cell_params", "date", "hour"),
                     ("balance_c2c", "date", "hour"),
                     ("balance_p2c", "date", "hour"),
                     ("recalibration", "date", "hour"),
                     ("soh", "date", "hour"),
                     ("q_sram", "date", "hour"),
                     ("step_current", "date", "hour")],
    }

    def _compute_report_range_from_tables(self, report_id: int, com_type: str):
        """Aggregate min/max (date||' '||hour) and total row count for a report
        across all tables that store its data. Used for legacy backfill and
        for foreign-DB imports."""
        if not self._conn:
            return "", "", 0
        tables = self._REPORT_RANGE_TABLES.get(com_type, [])
        t_start = ""
        t_end = ""
        total = 0
        for table, dcol, hcol in tables:
            try:
                row = self._conn.execute(
                    f"SELECT MIN({dcol} || ' ' || {hcol}), "
                    f"MAX({dcol} || ' ' || {hcol}), COUNT(*) "
                    f"FROM {table} WHERE report_id = ?",
                    (report_id,),
                ).fetchone()
                if not row:
                    continue
                mn, mx, cnt = row
                if cnt:
                    total += int(cnt)
                if mn and (not t_start or mn < t_start):
                    t_start = mn
                if mx and (not t_end or mx > t_end):
                    t_end = mx
            except Exception:
                continue
        return t_start, t_end, total

    def _backfill_report_ranges(self):
        """Populate t_start / t_end / sample_count for any legacy reports row
        whose values are still NULL. Called once at openDatabase()."""
        if not self._conn:
            return
        rows = self._conn.execute(
            "SELECT id, com_type FROM reports "
            "WHERE t_start IS NULL OR t_end IS NULL OR sample_count IS NULL"
        ).fetchall()
        n = len(rows)
        if n == 0:
            return
        # Reserve the 20%..95% slice of the loading bar for backfill progress
        BASE = 20.0
        SPAN = 75.0
        self._emit_progress(
            f"Reconstruyendo rango temporal de {n} reports…", BASE)
        for i, (rid, com_type) in enumerate(rows):
            t_start, t_end, total = self._compute_report_range_from_tables(
                rid, com_type or "")
            if t_start or t_end or total:
                self._update_report_range(rid, t_start, t_end, total)
            if i % 5 == 0 or i == n - 1:
                pct = BASE + SPAN * (i + 1) / n
                self._emit_progress(
                    f"Reconstruyendo report {i + 1}/{n} ({com_type or '?'})",
                    pct)

    # ── COM15 Parsing (monitoring data) ──

    @Slot(str, result="QVariantMap")
    def parseCom15(self, filepath: str):
        """Parse a COM15 MobaXterm log and insert BMS data into the database."""
        if not self._conn:
            return {"rows": 0, "error": "Database not open"}

        report_name = os.path.basename(filepath)
        if self._report_exists(report_name, "com15"):
            return {"rows": 0, "error": "already_processed"}

        self.parseStarted.emit()
        try:
            times, hours, lines = self._open_moba_log(filepath)
            report_id = self._insert_report(report_name, "com15")
            total_rows = 0

            i = 0
            while i < len(lines):
                line = lines[i]

                if "C2C established successfully;Injected" in line:
                    total_rows += self._parse_c2c(report_id, i, times, hours, lines)
                elif "P2C established successfully;" in line:
                    total_rows += self._parse_p2c(report_id, i, times, hours, lines)
                elif "******RECALIBRATION****" in line:
                    total_rows += self._parse_recalibration(report_id, i, times, hours, lines)
                elif "Update parameters" in line:
                    total_rows += self._parse_cell_params(report_id, i, times, hours, lines)
                elif "Obtained new Q !!" in line:
                    total_rows += self._parse_soh(report_id, i, times, hours, lines)
                elif "Write new Q on SRAM" in line:
                    total_rows += self._parse_qsram(report_id, i, times, hours, lines)
                elif "Restoring Battery ..." in line:
                    total_rows += self._parse_restoring_restart(report_id, i, times, hours, lines)

                i += 1

            self._conn.commit()
            # Persist time range (computed from inserted rows in this report)
            t_start, t_end, _ = self._compute_report_range_from_tables(
                report_id, "com15")
            self._update_report_range(report_id, t_start, t_end, total_rows)
            self.parseProgress.emit(f"COM15: {total_rows} registros insertados")
            self.parseFinished.emit(total_rows, "")
            self.dbChanged.emit()
            return {"rows": total_rows, "error": ""}
        except Exception as e:
            self.parseFinished.emit(0, str(e))
            return {"rows": 0, "error": str(e)}

    # ── COM14 Parsing (step current data) ──

    @Slot(str, result="QVariantMap")
    def parseCom14(self, filepath: str):
        """Parse a COM14 MobaXterm log and insert step-current data."""
        if not self._conn:
            return {"rows": 0, "error": "Database not open"}

        report_name = os.path.basename(filepath)
        if self._report_exists(report_name, "com14"):
            return {"rows": 0, "error": "already_processed"}

        self.parseStarted.emit()
        try:
            times, hours, lines = self._open_moba_log(filepath)
            report_id = self._insert_report(report_name, "com14")
            rows = []
            state_rows = []

            i = 0
            while i < len(lines):
                line = lines[i]

                # Step-current table block
                if i > 0 and "Cell_Id;Voltage(mV);Current(mA)" in lines[i - 1]:
                    j = i
                    while j < len(lines) and "INFO MAIN:" not in lines[j]:
                        parts = lines[j].replace(" ", "").split(";", 3)
                        if len(parts) >= 3:
                            rows.append((
                                report_id,
                                times[j] if j < len(times) else "",
                                hours[j] if j < len(hours) else "",
                                int(parts[0]),
                                float(parts[1]),
                                float(parts[2].replace("\n", "")),
                            ))
                        j += 1

                # System state transitions
                if "INFO MAIN: State " in line:
                    val = line.split("INFO MAIN: State ", 1)[1].strip()
                    state_rows.append((report_id, times[i], hours[i], "STATE", val))
                elif "INFO MAIN: Setting BALANCE to " in line:
                    val = line.split("INFO MAIN: Setting BALANCE to ", 1)[1].strip()
                    state_rows.append((report_id, times[i], hours[i], "BALANCE", val))

                i += 1

            if rows:
                self._conn.executemany(
                    "INSERT INTO step_current (report_id, date, hour, cell_id, voltage_mv, current_ma) "
                    "VALUES (?, ?, ?, ?, ?, ?)",
                    rows,
                )
            if state_rows:
                self._conn.executemany(
                    "INSERT INTO system_states (report_id, date, hour, event_type, value) "
                    "VALUES (?, ?, ?, ?, ?)",
                    state_rows,
                )
            if rows or state_rows:
                self._conn.commit()

            total = len(rows) + len(state_rows)
            t_start, t_end, _ = self._compute_report_range_from_tables(
                report_id, "com14")
            self._update_report_range(report_id, t_start, t_end, total)
            self.parseProgress.emit(f"COM14: {len(rows)} step_current + {len(state_rows)} estados")
            self.parseFinished.emit(total, "")
            self.dbChanged.emit()
            return {"rows": total, "error": ""}
        except Exception as e:
            self.parseFinished.emit(0, str(e))
            return {"rows": 0, "error": str(e)}

    # ── MobaXterm log reader (shared) ──

    def _open_moba_log(self, filepath: str):
        """Read a MobaXterm COM log and return (dates, hours, data_lines)."""
        with open(filepath, "r", encoding="utf-8", errors="replace") as f:
            raw = f.read()

        # Skip header (everything before first timestamp bracket)
        idx = raw.find("[")
        if idx > 0:
            raw = raw[idx:]

        times, hours, data_lines = [], [], []
        ts_re = re.compile(r"^\[(\d{4}-\d{2}-\d{2})\s+(\d{2}:\d{2}:\d{2})\]")
        current_date = ""
        current_hour = ""

        for line in raw.split("\n"):
            m = ts_re.match(line)
            if m:
                current_date = m.group(1)
                current_hour = m.group(2)
                rest = line[m.end():].strip()
                times.append(current_date)
                hours.append(current_hour)
                data_lines.append(rest)
            elif current_date:
                # Continuation line — same timestamp
                times.append(current_date)
                hours.append(current_hour)
                data_lines.append(line.strip())

        return times, hours, data_lines

    # ── Individual event parsers ──

    def _next_data_line(self, lines, idx, window=4):
        """Return index of the next non-empty data line within `window` entries, or -1."""
        for k in range(1, window + 1):
            j = idx + k
            if j >= len(lines):
                return -1
            if lines[j].strip():
                return j
        return -1

    def _parse_c2c(self, report_id, idx, times, hours, lines):
        """Parse C2C balancing event."""
        line = lines[idx]
        line = line.replace("INFO MONITORING: C2C established successfully;Injected ", "")
        parts = line.split(";", 10)
        if len(parts) < 8:
            return 0

        date = times[min(idx + 1, len(times) - 1)]
        hour = hours[min(idx + 1, len(hours) - 1)]
        cell_inj = parts[1].strip()
        v_inj = parts[3].strip()
        cell_sink = parts[5].strip()
        v_sink = parts[7].strip().replace("\n", "")

        # Look for balancing status
        # Note: colleague computes V_sink_sub_V_inj_mV as (v_inj - v_sink) despite the name;
        # we replicate for byte-for-byte CSV compatibility.
        try:
            v_diff = float(v_inj) - float(v_sink)
        except (TypeError, ValueError):
            v_diff = 0
        hour_bal, status, i_pack = "", "", 0
        for n in range(1, min(20, len(lines) - idx)):
            if "alancing" in lines[idx + n]:
                hour_bal = hours[idx + n] if idx + n < len(hours) else ""
                if "IPack" in lines[idx + n]:
                    status = "Stopped due to IPack"
                    m = re.search(r"IPack\s+([\d.]+)", lines[idx + n])
                    i_pack = float(m.group(1)) if m else 0
                else:
                    status = lines[idx + n].strip()
                break

        self._conn.execute(
            "INSERT INTO balance_c2c (report_id, date, hour, cell_id_inj, v_injected_mv, "
            "cell_id_sink, v_sinked_mv, v_diff_mv, hour_balancing, balancing_status, i_pack_ma) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (report_id, date, hour, cell_inj, v_inj, cell_sink, v_sink,
             v_diff, hour_bal, status, i_pack),
        )
        return 1

    def _parse_p2c(self, report_id, idx, times, hours, lines):
        """Parse P2C balancing event."""
        line = lines[idx].replace("INFO MONITORING: P2C established successfully;", "")
        parts = line.split(";", 4)
        if len(parts) < 4:
            return 0

        date = times[min(idx + 1, len(times) - 1)]
        hour = hours[min(idx + 1, len(hours) - 1)]
        cell_inj = parts[1].strip()
        v_inj = parts[3].strip().replace("\n", "")

        hour_bal, status, i_pack = "", "", 0
        for n in range(1, min(20, len(lines) - idx)):
            if "alancing" in lines[idx + n]:
                hour_bal = hours[idx + n] if idx + n < len(hours) else ""
                if "IPack" in lines[idx + n]:
                    status = "Stopped due to IPack"
                    m = re.search(r"IPack\s+([\d.]+)", lines[idx + n])
                    i_pack = float(m.group(1)) if m else 0
                else:
                    status = lines[idx + n].strip()
                break

        self._conn.execute(
            "INSERT INTO balance_p2c (report_id, date, hour, cell_id_inj, v_injected_mv, "
            "hour_balancing, balancing_status, i_pack_ma) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (report_id, date, hour, cell_inj, v_inj, hour_bal, status, i_pack),
        )
        return 1

    def _parse_cell_params(self, report_id, idx, times, hours, lines):
        """Parse 'Update parameters' cell param data."""
        j = self._next_data_line(lines, idx, window=4)
        if j < 0:
            return 0
        parts = lines[j].split(";", 24)
        if len(parts) < 24:
            return 0

        date = times[j]
        hour = hours[j]

        def c(i):
            return parts[i].strip().replace("\n", "")

        self._conn.execute(
            "INSERT INTO cell_params (report_id, date, hour, cell_id, "
            "raw_r0_mohm, filtered_r0_mohm, raw_r_mohm, filtered_r_mohm, "
            "raw_c_mf, filtered_c_mf, raw_soh_r_pct, r_bol, "
            "filtered_soh_r_pct, battery_soh_r_pct, battery_soh_c_pct) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (report_id, date, hour, c(1), c(3), c(5), c(7), c(9),
             c(11), c(13), c(15), c(17), c(19), c(21), c(23)),
        )
        return 1

    def _parse_recalibration(self, report_id, idx, times, hours, lines):
        """Parse RECALIBRATION event."""
        j = self._next_data_line(lines, idx, window=4)
        if j < 0:
            return 0
        parts = lines[j].split(";", 10)
        if len(parts) < 10:
            return 0

        date = times[j]
        hour = hours[j]

        def c(i):
            return parts[i].strip().replace("\n", "")

        self._conn.execute(
            "INSERT INTO recalibration (report_id, date, hour, cell_id, "
            "v_cell_mv, vt_estim_mv, recalibrated_soc_pct, initial_soc_pct) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (report_id, date, hour, c(1), c(3), c(5), c(7), c(9)),
        )
        return 1

    def _parse_soh(self, report_id, idx, times, hours, lines):
        """Parse SOH event (Obtained new Q) + Q V0 method data."""
        j = self._next_data_line(lines, idx, window=4)
        if j < 0:
            return 0
        parts = lines[j].split(";", 18)
        if len(parts) < 18:
            return 0

        date = times[j]
        hour = hours[j]

        def c(i):
            return parts[i].strip().replace("\n", "")

        # Look for Q V0 method data in the next few lines after the SOH data
        qv0 = [None] * 6  # measured_v, vt, voc, q_raw_v0, v0_init, v0_final
        for n in range(1, 10):
            k = j + n
            if k >= len(lines):
                break
            if "Q V0 method Parameters" in lines[k]:
                # data for Q V0 is next non-empty line after k
                qj = self._next_data_line(lines, k, window=4)
                if qj > 0:
                    qv_parts = lines[qj].split(";", 14)
                    if len(qv_parts) >= 14:
                        qv0 = [
                            qv_parts[3].strip(),
                            qv_parts[5].strip(),
                            qv_parts[7].strip(),
                            qv_parts[9].strip(),
                            qv_parts[11].strip(),
                            qv_parts[13].strip().replace("\n", ""),
                        ]
                break

        self._conn.execute(
            "INSERT INTO soh (report_id, date, hour, cell_id, q_bol_c, calc_raw_q_c, "
            "filtered_q_c, initial_soc_pct, final_soc_pct, counted_coulombs, "
            "calc_raw_soh_c_pct, filtered_soh_c_pct, measured_v_mv, estimated_vt_mv, "
            "calc_voc_mv, calc_raw_q_c_v0, initial_v0_mv, final_estimated_v0_mv) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (report_id, date, hour, c(1), c(3), c(5), c(7), c(9), c(11), c(13),
             c(15), c(17), qv0[0], qv0[1], qv0[2], qv0[3], qv0[4], qv0[5]),
        )
        return 1

    def _parse_qsram(self, report_id, idx, times, hours, lines):
        """Parse 'Write new Q on SRAM' data (multi-line block, one per cell)."""
        count = 0
        base_hour = hours[idx]
        for n in range(1, 60):
            j = idx + n
            if j >= len(lines):
                break
            if hours[j] != base_hour:
                break
            ln = lines[j].strip()
            if not ln or "Cell ID" not in ln:
                continue
            parts = ln.split(";", 4)
            if len(parts) >= 4:
                self._conn.execute(
                    "INSERT INTO q_sram (report_id, date, hour, cell_id, q) "
                    "VALUES (?, ?, ?, ?, ?)",
                    (report_id, times[j], hours[j],
                     parts[1].strip(), parts[3].strip().replace("\n", "")),
                )
                count += 1
        return count

    def _parse_restoring_restart(self, report_id, idx, times, hours, lines):
        """Parse a full 'Restoring Battery/Cells/Q/Cell Parameters' block (one system restart)."""
        date = times[idx]
        hour = hours[idx]

        bat_soh_r = None
        bat_soh_c = None
        # per-cell data: cid -> {soc, soh_c, soh_r, q, r0, r, c_cap}
        cells = {}

        for k in range(1, 400):
            j = idx + k
            if j >= len(lines):
                break
            ln = lines[j].strip()
            if not ln:
                continue
            # Stop when system starts running (end of restore block)
            if ("State RUNNING" in ln or "SDADC RUNNING" in ln or
                    "PEUs RUNNING" in ln or "C2C established" in ln or
                    "RECALIBRATION" in ln):
                break

            # Battery restore line: "SOC (%) ;  51.200;SOH C (%) ;  88.800;SOH R (%) ;  54.000"
            if ln.startswith("SOC (%)") and "SOH C" in ln and "SOH R" in ln:
                parts = ln.split(";")
                try:
                    bat_soh_c = float(parts[3].strip())
                    bat_soh_r = float(parts[5].strip())
                except (IndexError, ValueError):
                    pass

            # Per-cell SOH line: "Cell ID ; 1;SOC (%) ;  50.400;SOH C (%) ;  93.199;SOH R (%) ;  64.000"
            elif "Cell ID" in ln and "SOH C" in ln and "SOH R" in ln:
                parts = ln.split(";")
                try:
                    cid = int(float(parts[1].strip()))
                    soh_c = float(parts[5].strip())
                    soh_r = float(parts[7].strip())
                    if cid not in cells:
                        cells[cid] = {}
                    cells[cid].update({"soh_c": soh_c, "soh_r": soh_r})
                except (IndexError, ValueError):
                    pass

            # Per-cell Q line: "Cell ID; 1 ;Q ;  61464.000"
            elif "Cell ID" in ln and ";Q ;" in ln:
                parts = ln.split(";")
                try:
                    cid = int(float(parts[1].strip()))
                    q = float(parts[3].strip())
                    if cid not in cells:
                        cells[cid] = {}
                    cells[cid]["q"] = q
                except (IndexError, ValueError):
                    pass

            # Per-cell impedance line: "Cell ID; 1;R0 (mOhm) ;  63.180;R (mOhm) ;  36.880;C (mF) ;  350.000"
            elif "Cell ID" in ln and "R0 (mOhm)" in ln:
                parts = ln.split(";")
                try:
                    cid = int(float(parts[1].strip()))
                    r0 = float(parts[3].strip())
                    r = float(parts[5].strip())
                    c_cap = float(parts[7].strip())
                    if cid not in cells:
                        cells[cid] = {}
                    cells[cid].update({"r0": r0, "r": r, "c_cap": c_cap})
                except (IndexError, ValueError):
                    pass

        if not cells:
            return 0

        count = 0
        for cid in sorted(cells.keys()):
            cell = cells[cid]
            if "r0" in cell or "soh_r" in cell:
                self._conn.execute(
                    "INSERT INTO cell_params (report_id, date, hour, cell_id, "
                    "raw_r0_mohm, filtered_r0_mohm, raw_r_mohm, filtered_r_mohm, "
                    "raw_c_mf, filtered_c_mf, raw_soh_r_pct, filtered_soh_r_pct, "
                    "filtered_soh_c_pct, battery_soh_r_pct, battery_soh_c_pct) "
                    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    (report_id, date, hour, cid,
                     cell.get("r0"), cell.get("r0"),
                     cell.get("r"), cell.get("r"),
                     cell.get("c_cap"), cell.get("c_cap"),
                     cell.get("soh_r"), cell.get("soh_r"),
                     cell.get("soh_c"),
                     bat_soh_r, bat_soh_c),
                )
                count += 1
            if "q" in cell:
                self._conn.execute(
                    "INSERT INTO q_sram (report_id, date, hour, cell_id, q) "
                    "VALUES (?, ?, ?, ?, ?)",
                    (report_id, date, hour, cid, cell["q"]),
                )
                count += 1
        return count

    # ── Query methods for charts ──

    @Slot(result="QVariantList")
    def getTableList(self):
        """Return list of available BMS data tables."""
        return [
            "balance_c2c", "balance_p2c", "cell_params",
            "recalibration", "soh", "q_sram", "step_current",
        ]

    def _parse_cell_group(self, cell_group: str):
        """Parse group text like '1-8' into integer bounds (lo, hi)."""
        try:
            parts = cell_group.split("-")
            lo, hi = int(parts[0]), int(parts[1])
            lo = max(1, min(24, lo))
            hi = max(1, min(24, hi))
            if lo > hi:
                lo, hi = hi, lo
            return lo, hi
        except Exception:
            return 1, 8

    @Slot(result="QVariantMap")
    def querySohBattery(self):
        """Query battery-level SOH R and SOH C over time."""
        if not self._conn:
            return {"x": [], "series": [], "error": "Database not open"}
        try:
            cur = self._conn.execute(
                "SELECT date || ' ' || hour AS ts, "
                "CAST(battery_soh_r_pct AS REAL), CAST(battery_soh_c_pct AS REAL) "
                "FROM cell_params "
                "WHERE battery_soh_r_pct IS NOT NULL "
                "ORDER BY ts"
            )
            x, y_r, y_c = [], [], []
            for ts, sohr, sohc in cur.fetchall():
                try:
                    x.append(ts)
                    y_r.append(float(sohr) if sohr is not None else None)
                    y_c.append(float(sohc) if sohc is not None else None)
                except (ValueError, TypeError):
                    pass
            return {
                "x": x,
                "series": [
                    {"name": "SOH R Battery (%)", "y": y_r},
                    {"name": "SOH C Battery (%)", "y": y_c},
                ],
                "error": "",
            }
        except Exception as e:
            return {"x": [], "series": [], "error": str(e)}

    @Slot(str, result="QVariantMap")
    def querySohTimeSeries(self, cell_filter: str = ""):
        """Query SOH R and SOH C over time, grouped by cell."""
        if not self._conn:
            return {"x": [], "series": [], "error": "Database not open"}
        try:
            where = ""
            params = ()
            if cell_filter:
                where = " WHERE cp.cell_id = ?"
                params = (cell_filter,)

            # SOH R from cell_params
            cur = self._conn.execute(
                "SELECT date || ' ' || hour AS ts, battery_soh_r_pct, battery_soh_c_pct "
                f"FROM cell_params{where} ORDER BY ts",
                params,
            )
            rows = cur.fetchall()
            x = [r[0] for r in rows]
            soh_r = [r[1] for r in rows]
            soh_c = [r[2] for r in rows]
            return {
                "x": x,
                "series": [
                    {"name": "SOH R (%)", "y": soh_r},
                    {"name": "SOH C (%)", "y": soh_c},
                ],
                "error": "",
            }
        except Exception as e:
            return {"x": [], "series": [], "error": str(e)}

    @Slot(str, result="QVariantMap")
    def queryCellImpedance(self, cell_group: str = "1-8"):
        """Query R+R0 over time for a cell group.
        cell_group: '1-8', '9-16', or '17-24'"""
        if not self._conn:
            return {"x": [], "series": [], "error": "Database not open"}
        try:
            parts = cell_group.split("-")
            lo, hi = int(parts[0]), int(parts[1])
            cur = self._conn.execute(
                "SELECT date || ' ' || hour AS ts, cell_id, "
                "CAST(filtered_r0_mohm AS REAL) + CAST(filtered_r_mohm AS REAL) AS r_total "
                "FROM cell_params WHERE CAST(cell_id AS INTEGER) BETWEEN ? AND ? "
                "ORDER BY ts, cell_id",
                (lo, hi),
            )
            rows = cur.fetchall()
            # Group by cell
            from collections import defaultdict
            cells = defaultdict(lambda: {"x": [], "y": []})
            for ts, cid, r_total in rows:
                cells[int(float(cid))]["x"].append(ts)
                cells[int(float(cid))]["y"].append(r_total)

            series = []
            for cid in sorted(cells.keys()):
                series.append({
                    "name": f"Cell {cid}",
                    "x": cells[cid]["x"],
                    "y": cells[cid]["y"],
                })
            return {"series": series, "error": ""}
        except Exception as e:
            return {"series": [], "error": str(e)}

    @Slot(str, str, result="QVariantMap")
    def queryRR0ByCell(self, cell_group: str = "1-8", periods_json: str = ""):
        """Query R0, R and (R0+R) for each cell in a group."""
        if not self._conn:
            return {"series_r0": [], "series_r": [], "series_rr0": [], "error": "Database not open"}
        try:
            lo, hi = self._parse_cell_group(cell_group)
            cur = self._conn.execute(
                "SELECT date || ' ' || hour AS ts, CAST(cell_id AS INTEGER) AS cid, "
                "CAST(filtered_r0_mohm AS REAL) AS r0, CAST(filtered_r_mohm AS REAL) AS r "
                "FROM cell_params "
                "WHERE cid BETWEEN ? AND ? "
                "ORDER BY cid, ts",
                (lo, hi),
            )
            # Parse periods if provided
            periods = None
            if periods_json:
                import json
                from datetime import datetime
                try:
                    periods = json.loads(periods_json)
                    periods = [(
                        datetime.strptime(p["start"], "%Y-%m-%d %H:%M:%S"),
                        datetime.strptime(p["end"], "%Y-%m-%d %H:%M:%S")
                    ) for p in periods]
                except Exception:
                    periods = None
            from collections import defaultdict
            cells_r0 = defaultdict(lambda: {"x": [], "y": []})
            cells_r = defaultdict(lambda: {"x": [], "y": []})
            cells_rr0 = defaultdict(lambda: {"x": [], "y": []})
            for ts, cid, r0, r in cur.fetchall():
                try:
                    # Filtrado por periodos
                    if periods:
                        ts_dt = datetime.strptime(ts, "%Y-%m-%d %H:%M:%S")
                        if not any(start <= ts_dt <= end for (start, end) in periods):
                            continue
                    vr0 = float(r0) if r0 is not None else 0.0
                    vr = float(r) if r is not None else 0.0
                    cell = int(cid)
                    cells_r0[cell]["x"].append(ts)
                    cells_r0[cell]["y"].append(vr0)
                    cells_r[cell]["x"].append(ts)
                    cells_r[cell]["y"].append(vr)
                    cells_rr0[cell]["x"].append(ts)
                    cells_rr0[cell]["y"].append(vr0 + vr)
                except (ValueError, TypeError):
                    pass

            series_r0 = [{"name": f"Cell {c}", "x": cells_r0[c]["x"], "y": cells_r0[c]["y"]}
                         for c in sorted(cells_r0.keys())]
            series_r = [{"name": f"Cell {c}", "x": cells_r[c]["x"], "y": cells_r[c]["y"]}
                        for c in sorted(cells_r.keys())]
            series_rr0 = [{"name": f"Cell {c}", "x": cells_rr0[c]["x"], "y": cells_rr0[c]["y"]}
                          for c in sorted(cells_rr0.keys())]
            return {
                "series_r0": series_r0,
                "series_r": series_r,
                "series_rr0": series_rr0,
                "error": "",
            }
        except Exception as e:
            return {"series_r0": [], "series_r": [], "series_rr0": [], "error": str(e)}

    @Slot(result="QVariantMap")
    def queryBalancingHistogram(self):
        """Query C2C and P2C balancing counts per cell for histogram."""
        if not self._conn:
            return {"error": "Database not open"}
        try:
            result = {"c2c_inj": [0] * 24, "c2c_sink": [0] * 24, "p2c_inj": [0] * 24}

            # C2C
            cur = self._conn.execute(
                "SELECT CAST(cell_id_inj AS INTEGER) AS cid, COUNT(*) FROM balance_c2c GROUP BY cid"
            )
            for cid, cnt in cur.fetchall():
                if 1 <= cid <= 24:
                    result["c2c_inj"][cid - 1] = cnt

            cur = self._conn.execute(
                "SELECT CAST(cell_id_sink AS INTEGER) AS cid, COUNT(*) FROM balance_c2c GROUP BY cid"
            )
            for cid, cnt in cur.fetchall():
                if 1 <= cid <= 24:
                    result["c2c_sink"][cid - 1] = cnt

            # P2C
            cur = self._conn.execute(
                "SELECT CAST(cell_id_inj AS INTEGER) AS cid, COUNT(*) FROM balance_p2c GROUP BY cid"
            )
            for cid, cnt in cur.fetchall():
                if 1 <= cid <= 24:
                    result["p2c_inj"][cid - 1] = cnt

            result["error"] = ""
            return result
        except Exception as e:
            return {"error": str(e)}

    @Slot(str, str, result="QVariantMap")
    def querySohPerCell(self, cell_group: str = "1-8", periods_json: str = ""):
        """Query SOH R and SOH C per individual cell for scatter plot.
        Returns index-based and time-based series per cell."""
        if not self._conn:
            return {"series_sohr": [], "series_sohc": [], "error": "Database not open"}
        try:
            parts = cell_group.split("-")
            lo, hi = int(parts[0]), int(parts[1])
            cur = self._conn.execute(
                "SELECT date || ' ' || hour AS ts, CAST(cell_id AS INTEGER) AS cid, "
                "COALESCE(CAST(filtered_soh_r_pct AS REAL), CAST(battery_soh_r_pct AS REAL)) AS sohr, "
                "COALESCE(CAST(filtered_soh_c_pct AS REAL), CAST(battery_soh_c_pct AS REAL)) AS sohc "
                "FROM cell_params WHERE cid BETWEEN ? AND ? "
                "AND (filtered_soh_r_pct IS NOT NULL OR battery_soh_r_pct IS NOT NULL) "
                "ORDER BY ts, cid",
                (lo, hi),
            )

            # Parse periods if provided
            periods = None
            if periods_json:
                import json
                from datetime import datetime
                try:
                    periods = json.loads(periods_json)
                    # Convert to tuples of (start_dt, end_dt)
                    periods = [(
                        datetime.strptime(p["start"], "%Y-%m-%d %H:%M:%S"),
                        datetime.strptime(p["end"], "%Y-%m-%d %H:%M:%S")
                    ) for p in periods]
                except Exception:
                    periods = None

            from collections import defaultdict
            cells_r = defaultdict(lambda: {"ts": [], "idx": [], "y": []})
            cells_c = defaultdict(lambda: {"ts": [], "idx": [], "y": []})
            counters = defaultdict(int)
            for ts, cid, sohr, sohc in cur.fetchall():
                try:
                    # Filtrado por periodos
                    if periods:
                        ts_dt = datetime.strptime(ts, "%Y-%m-%d %H:%M:%S")
                        if not any(start <= ts_dt <= end for (start, end) in periods):
                            continue
                    vr = float(sohr)
                    vc = float(sohc)
                    if len(str(sohr)) > 6 or len(str(sohc)) > 6:
                        continue
                    cells_r[cid]["ts"].append(ts)
                    cells_r[cid]["idx"].append(counters[cid])
                    cells_r[cid]["y"].append(vr)
                    cells_c[cid]["ts"].append(ts)
                    cells_c[cid]["idx"].append(counters[cid])
                    cells_c[cid]["y"].append(vc)
                    counters[cid] += 1
                except (ValueError, TypeError):
                    pass

            series_r, series_c = [], []
            for cid in sorted(cells_r.keys()):
                series_r.append({"name": f"Cell {cid}", "y": cells_r[cid]["y"],
                                 "idx": cells_r[cid]["idx"], "ts": cells_r[cid]["ts"]})
                series_c.append({"name": f"Cell {cid}", "y": cells_c[cid]["y"],
                                 "idx": cells_c[cid]["idx"], "ts": cells_c[cid]["ts"]})
            return {"series_sohr": series_r, "series_sohc": series_c, "error": ""}
        except Exception as e:
            return {"series_sohr": [], "series_sohc": [], "error": str(e)}

    @Slot(str, result="QVariantMap")
    def queryEocEod(self, cell_group: str = "1-8"):
        """Detect EOC/EOD events from soh table by coulombs sign change per cell group.
        EOC: coulombs changes from + to -, EOD: coulombs changes from - to +."""
        if not self._conn:
            return {"eoc": [], "eod": [], "error": "Database not open"}
        try:
            parts = cell_group.split("-")
            lo, hi = int(parts[0]), int(parts[1])
            cur = self._conn.execute(
                "SELECT date || ' ' || hour AS ts, CAST(cell_id AS INTEGER) AS cid, "
                "CAST(counted_coulombs AS REAL) AS coulombs, "
                "CAST(measured_v_mv AS REAL) AS vmv, "
                "CAST(final_soc_pct AS REAL) AS soc "
                "FROM soh WHERE cid BETWEEN ? AND ? ORDER BY cid, ts",
                (lo, hi),
            )
            from collections import defaultdict
            by_cell = defaultdict(list)
            for ts, cid, coulombs, vmv, soc in cur.fetchall():
                try:
                    cl = float(str(coulombs).strip())
                    v = float(str(vmv).strip()) if vmv else None
                    s = float(str(soc).strip()) if soc else None
                    if len(str(coulombs)) < 9:
                        by_cell[cid].append({"ts": ts, "cl": cl, "v": v, "soc": s})
                except (ValueError, TypeError):
                    pass

            eoc_pts, eod_pts = [], []
            for cid in sorted(by_cell.keys()):
                rows = by_cell[cid]
                for j in range(len(rows) - 1):
                    cl0 = rows[j]["cl"]
                    cl1 = rows[j + 1]["cl"]
                    if cl0 > 0 and cl1 < 0:  # EOC
                        eoc_pts.append({"ts": rows[j]["ts"], "cid": cid,
                                        "v": rows[j]["v"], "soc": rows[j]["soc"]})
                    elif cl0 < 0 and cl1 > 0:  # EOD
                        eod_pts.append({"ts": rows[j]["ts"], "cid": cid,
                                        "v": rows[j]["v"], "soc": rows[j]["soc"]})
            # Add sequential index
            for i, pt in enumerate(eoc_pts):
                pt["idx"] = i
            for i, pt in enumerate(eod_pts):
                pt["idx"] = i
            return {"eoc": eoc_pts, "eod": eod_pts, "error": ""}
        except Exception as e:
            return {"eoc": [], "eod": [], "error": str(e)}

    @Slot(str, str, result="QVariantMap")
    def queryEocEodSeries(self, cell_group: str = "1-8", periods_json: str = ""):
        """Return chart-friendly EOC/EOD series for voltage and SOC."""
        # Use periods_json to filter after query
        base = self.queryEocEod(cell_group)
        if base.get("error"):
            return {
                "series_voltage": [],
                "series_soc": [],
                "eoc": [],
                "eod": [],
                "error": base.get("error", ""),
            }
        eoc = base.get("eoc", [])
        eod = base.get("eod", [])
        # Filtrado por periodos
        periods = None
        if periods_json:
            import json
            from datetime import datetime
            try:
                periods = json.loads(periods_json)
                periods = [(
                    datetime.strptime(p["start"], "%Y-%m-%d %H:%M:%S"),
                    datetime.strptime(p["end"], "%Y-%m-%d %H:%M:%S")
                ) for p in periods]
            except Exception:
                periods = None
        def filter_periods(arr):
            if not periods:
                return arr
            out = []
            for p in arr:
                try:
                    ts_dt = datetime.strptime(p.get("ts"), "%Y-%m-%d %H:%M:%S")
                    if any(start <= ts_dt <= end for (start, end) in periods):
                        out.append(p)
                except Exception:
                    pass
            return out
        eoc = filter_periods(eoc)
        eod = filter_periods(eod)
        eoc_idx = [p.get("idx", i) for i, p in enumerate(eoc)]
        eod_idx = [p.get("idx", i) for i, p in enumerate(eod)]
        series_voltage = [
            {"name": "EOC V(mV)", "x": eoc_idx, "idx": eoc_idx,
             "ts": [p.get("ts") for p in eoc], "y": [p.get("v") for p in eoc]},
            {"name": "EOD V(mV)", "x": eod_idx, "idx": eod_idx,
             "ts": [p.get("ts") for p in eod], "y": [p.get("v") for p in eod]},
        ]
        series_soc = [
            {"name": "EOC SOC(%)", "x": eoc_idx, "idx": eoc_idx,
             "ts": [p.get("ts") for p in eoc], "y": [p.get("soc") for p in eoc]},
            {"name": "EOD SOC(%)", "x": eod_idx, "idx": eod_idx,
             "ts": [p.get("ts") for p in eod], "y": [p.get("soc") for p in eod]},
        ]
        return {
            "series_voltage": series_voltage,
            "series_soc": series_soc,
            "eoc": eoc,
            "eod": eod,
            "error": "",
        }

    @Slot(str, result="QVariantMap")
    def querySocData(self, cell_group: str = "1-8"):
        """Query SOC (initial/final) per cell group from soh table."""
        if not self._conn:
            return {"series_init": [], "series_final": [], "error": "Database not open"}
        try:
            parts = cell_group.split("-")
            lo, hi = int(parts[0]), int(parts[1])
            cur = self._conn.execute(
                "SELECT date || ' ' || hour AS ts, CAST(cell_id AS INTEGER) AS cid, "
                "CAST(initial_soc_pct AS REAL) AS soc_init, "
                "CAST(final_soc_pct AS REAL) AS soc_final "
                "FROM soh WHERE cid BETWEEN ? AND ? "
                "AND initial_soc_pct IS NOT NULL "
                "ORDER BY cid, ts",
                (lo, hi),
            )
            from collections import defaultdict
            cells_i = defaultdict(lambda: {"ts": [], "idx": [], "y": []})
            cells_f = defaultdict(lambda: {"ts": [], "idx": [], "y": []})
            counters = defaultdict(int)
            for ts, cid, si, sf in cur.fetchall():
                try:
                    vi = float(str(si).strip())
                    vf = float(str(sf).strip())
                    if len(str(si)) > 7 or len(str(sf)) > 7:
                        continue
                    cells_i[cid]["ts"].append(ts)
                    cells_i[cid]["idx"].append(counters[cid])
                    cells_i[cid]["y"].append(vi)
                    cells_f[cid]["ts"].append(ts)
                    cells_f[cid]["idx"].append(counters[cid])
                    cells_f[cid]["y"].append(vf)
                    counters[cid] += 1
                except (ValueError, TypeError):
                    pass
            series_i = [{"name": f"Cell {c}", "y": cells_i[c]["y"],
                         "idx": cells_i[c]["idx"], "ts": cells_i[c]["ts"]}
                        for c in sorted(cells_i.keys())]
            series_f = [{"name": f"Cell {c}", "y": cells_f[c]["y"],
                         "idx": cells_f[c]["idx"], "ts": cells_f[c]["ts"]}
                        for c in sorted(cells_f.keys())]
            return {"series_init": series_i, "series_final": series_f, "error": ""}
        except Exception as e:
            return {"series_init": [], "series_final": [], "error": str(e)}

    @Slot(str, str, result="QVariantMap")
    def querySocEocEodSeries(self, cell_group: str = "1-8", periods_json: str = ""):
        """Return SOC series plus EOC/EOD markers in one payload."""
        soc = self.querySocData(cell_group)
        eoc_eod = self.queryEocEod(cell_group)
        # Filtrado por periodos
        periods = None
        if periods_json:
            import json
            from datetime import datetime
            try:
                periods = json.loads(periods_json)
                periods = [(
                    datetime.strptime(p["start"], "%Y-%m-%d %H:%M:%S"),
                    datetime.strptime(p["end"], "%Y-%m-%d %H:%M:%S")
                ) for p in periods]
            except Exception:
                periods = None
        def filter_series(series):
            if not periods:
                return series
            out = []
            for s in series:
                ts_list = s.get("ts", [])
                mask = [any(start <= datetime.strptime(ts, "%Y-%m-%d %H:%M:%S") <= end for (start, end) in periods) for ts in ts_list]
                # Filtrar todos los campos por mask
                filtered = {k: [v for v, m in zip(s[k], mask) if m] if isinstance(s[k], list) else s[k] for k in s}
                out.append(filtered)
            return out
        def filter_periods(arr):
            if not periods:
                return arr
            out = []
            for p in arr:
                try:
                    ts_dt = datetime.strptime(p.get("ts"), "%Y-%m-%d %H:%M:%S")
                    if any(start <= ts_dt <= end for (start, end) in periods):
                        out.append(p)
                except Exception:
                    pass
            return out
        if soc.get("error"):
            return {
                "series_init": [],
                "series_final": [],
                "eoc": [],
                "eod": [],
                "error": soc.get("error", ""),
            }
        if eoc_eod.get("error"):
            return {
                "series_init": [],
                "series_final": [],
                "eoc": [],
                "eod": [],
                "error": eoc_eod.get("error", ""),
            }
        return {
            "series_init": filter_series(soc.get("series_init", [])),
            "series_final": filter_series(soc.get("series_final", [])),
            "eoc": filter_periods(eoc_eod.get("eoc", [])),
            "eod": filter_periods(eoc_eod.get("eod", [])),
            "error": "",
        }

    @Slot(str, str, result="QVariantMap")
    def queryQPerCell(self, cell_group: str = "1-8", periods_json: str = ""):
        """Query filtered Q and raw Q per cell from soh table."""
        if not self._conn:
            return {"series_q": [], "series_qraw": [], "error": "Database not open"}
        try:
            parts = cell_group.split("-")
            lo, hi = int(parts[0]), int(parts[1])
            cur = self._conn.execute(
                "SELECT date || ' ' || hour AS ts, CAST(cell_id AS INTEGER) AS cid, "
                "CAST(filtered_q_c AS REAL) AS qf, CAST(calc_raw_q_c AS REAL) AS qr "
                "FROM soh WHERE CAST(cell_id AS INTEGER) BETWEEN ? AND ? "
                "AND filtered_q_c IS NOT NULL "
                "UNION ALL "
                "SELECT date || ' ' || hour AS ts, CAST(cell_id AS INTEGER) AS cid, "
                "CAST(q AS REAL) AS qf, CAST(q AS REAL) AS qr "
                "FROM q_sram WHERE CAST(cell_id AS INTEGER) BETWEEN ? AND ? "
                "ORDER BY cid, ts",
                (lo, hi, lo, hi),
            )
            # Parse periods if provided
            periods = None
            if periods_json:
                import json
                from datetime import datetime
                try:
                    periods = json.loads(periods_json)
                    periods = [(
                        datetime.strptime(p["start"], "%Y-%m-%d %H:%M:%S"),
                        datetime.strptime(p["end"], "%Y-%m-%d %H:%M:%S")
                    ) for p in periods]
                except Exception:
                    periods = None
            from collections import defaultdict
            cells_qf = defaultdict(lambda: {"ts": [], "idx": [], "y": []})
            cells_qr = defaultdict(lambda: {"ts": [], "idx": [], "y": []})
            counters = defaultdict(int)
            for ts, cid, qf, qr in cur.fetchall():
                try:
                    # Filtrado por periodos
                    if periods:
                        ts_dt = datetime.strptime(ts, "%Y-%m-%d %H:%M:%S")
                        if not any(start <= ts_dt <= end for (start, end) in periods):
                            continue
                    vf = float(str(qf).strip())
                    vr = float(str(qr).strip()) if qr else vf
                    cells_qf[cid]["ts"].append(ts)
                    cells_qf[cid]["idx"].append(counters[cid])
                    cells_qf[cid]["y"].append(vf)
                    cells_qr[cid]["ts"].append(ts)
                    cells_qr[cid]["idx"].append(counters[cid])
                    cells_qr[cid]["y"].append(vr)
                    counters[cid] += 1
                except (ValueError, TypeError):
                    pass
            series_f = [{"name": f"Cell {c}", "y": cells_qf[c]["y"],
                         "idx": cells_qf[c]["idx"], "ts": cells_qf[c]["ts"]}
                        for c in sorted(cells_qf.keys())]
            series_r = [{"name": f"Cell {c}", "y": cells_qr[c]["y"],
                         "idx": cells_qr[c]["idx"], "ts": cells_qr[c]["ts"]}
                        for c in sorted(cells_qr.keys())]
            return {"series_q": series_f, "series_qraw": series_r, "error": ""}
        except Exception as e:
            return {"series_q": [], "series_qraw": [], "error": str(e)}

    @Slot(str, str, result="QVariantMap")
    def queryRecalibration(self, cell_group: str = "1-8", periods_json: str = ""):
        """Query recalibration Vcell per cell group."""
        if not self._conn:
            return {"series": [], "error": "Database not open"}
        try:
            parts = cell_group.split("-")
            lo, hi = int(parts[0]), int(parts[1])
            cur = self._conn.execute(
                "SELECT date || ' ' || hour AS ts, CAST(cell_id AS INTEGER) AS cid, "
                "CAST(v_cell_mv AS REAL) AS v, "
                "CAST(recalibrated_soc_pct AS REAL) AS soc "
                "FROM recalibration WHERE cid BETWEEN ? AND ? "
                "ORDER BY cid, ts",
                (lo, hi),
            )
            # Parse periods if provided
            periods = None
            if periods_json:
                import json
                from datetime import datetime
                try:
                    periods = json.loads(periods_json)
                    periods = [(
                        datetime.strptime(p["start"], "%Y-%m-%d %H:%M:%S"),
                        datetime.strptime(p["end"], "%Y-%m-%d %H:%M:%S")
                    ) for p in periods]
                except Exception:
                    periods = None
            from collections import defaultdict
            cells = defaultdict(lambda: {"ts": [], "idx": [], "v": [], "soc": []})
            counters = defaultdict(int)
            for ts, cid, v, soc in cur.fetchall():
                try:
                    # Filtrado por periodos
                    if periods:
                        ts_dt = datetime.strptime(ts, "%Y-%m-%d %H:%M:%S")
                        if not any(start <= ts_dt <= end for (start, end) in periods):
                            continue
                    cells[cid]["ts"].append(ts)
                    cells[cid]["idx"].append(counters[cid])
                    cells[cid]["v"].append(float(str(v).strip()) if v else None)
                    cells[cid]["soc"].append(float(str(soc).strip()) if soc else None)
                    counters[cid] += 1
                except (ValueError, TypeError):
                    pass
            series = [{"name": f"Cell {c}", "y": cells[c]["v"],
                       "soc": cells[c]["soc"], "idx": cells[c]["idx"]}
                      for c in sorted(cells.keys())]
            return {"series": series, "error": ""}
        except Exception as e:
            return {"series": [], "error": str(e)}

    @Slot(result="QVariantMap")
    def queryRecalibrationAll(self):
        """Return recalibration data for all 24 cells: v_cell, vt_estim, initial_soc, recal_soc.
        Arrays indexed 0-23 (cell 1-24)."""
        if not self._conn:
            return {"v_cell": [], "vt_estim": [], "initial_soc": [], "recal_soc": [], "error": "Database not open"}
        try:
            cur = self._conn.execute(
                "SELECT CAST(cell_id AS INTEGER) AS cid, "
                "CAST(v_cell_mv AS REAL), CAST(vt_estim_mv AS REAL), "
                "CAST(initial_soc_pct AS REAL), CAST(recalibrated_soc_pct AS REAL) "
                "FROM recalibration ORDER BY cid"
            )
            rows = cur.fetchall()
            if not rows:
                return {"v_cell": [], "vt_estim": [], "initial_soc": [], "recal_soc": [], "error": ""}
            # Build per-cell arrays; take last recalibration event per cell
            from collections import defaultdict
            latest = {}
            for cid, v, vt, soc_i, soc_r in rows:
                latest[int(cid)] = (float(v) if v is not None else 0,
                                    float(vt) if vt is not None else 0,
                                    float(soc_i) if soc_i is not None else 0,
                                    float(soc_r) if soc_r is not None else 0)
            v_cell = [latest.get(c, (0,0,0,0))[0] for c in range(1, 25)]
            vt_estim = [latest.get(c, (0,0,0,0))[1] for c in range(1, 25)]
            initial_soc = [latest.get(c, (0,0,0,0))[2] for c in range(1, 25)]
            recal_soc = [latest.get(c, (0,0,0,0))[3] for c in range(1, 25)]
            return {"v_cell": v_cell, "vt_estim": vt_estim,
                    "initial_soc": initial_soc, "recal_soc": recal_soc, "error": ""}
        except Exception as e:
            return {"v_cell": [], "vt_estim": [], "initial_soc": [], "recal_soc": [], "error": str(e)}

    @Slot(result="QVariantMap")
    def queryCom14States(self):
        """Return COM14 state timeline.
        {
          events: [{t: 'YYYY-MM-DD HH:MM:SS', type: 'STATE'|'BALANCE', value: str, ts_ms: float}, ...],
          t_min_ms: float, t_max_ms: float, error: str
        }"""
        if not self._conn:
            return {"events": [], "t_min_ms": 0, "t_max_ms": 0, "error": "Database not open"}
        try:
            cur = self._conn.execute(
                "SELECT date, hour, event_type, value FROM system_states "
                "WHERE date != '' ORDER BY date, hour, id"
            )
            events = []
            t_min = None
            t_max = None
            for date, hour, ev_type, value in cur.fetchall():
                try:
                    dt = datetime.strptime(f"{date} {hour}", "%Y-%m-%d %H:%M:%S")
                except ValueError:
                    continue
                ts_ms = dt.timestamp() * 1000.0
                if t_min is None or ts_ms < t_min:
                    t_min = ts_ms
                if t_max is None or ts_ms > t_max:
                    t_max = ts_ms
                events.append({
                    "t": f"{date} {hour}",
                    "type": ev_type,
                    "value": value,
                    "ts_ms": ts_ms,
                })
            return {
                "events": events,
                "t_min_ms": t_min or 0,
                "t_max_ms": t_max or 0,
                "error": "",
            }
        except Exception as e:
            return {"events": [], "t_min_ms": 0, "t_max_ms": 0, "error": str(e)}

    # ── CSV export (matches colleague's format) ──

    # Map internal (table, col) -> exported (file_stem, col_name)
    # Order of cols here defines export order. First 2 are always (date, hour)→(Date, Hour)
    _CSV_EXPORT_MAP = {
        "balance_c2c": ("balance", [
            ("date", "Date"), ("hour", "Hour"),
            ("cell_id_inj", "Cell_id_inj"), ("v_injected_mv", "V_injected_mV"),
            ("cell_id_sink", "Cell_id_sink"), ("v_sinked_mv", "V_Sinked_mV"),
            ("v_diff_mv", "V_sink_sub_V_inj_mV"),
            ("hour_balancing", "Hour_balancing"),
            ("balancing_status", "Balacing_status"),
            ("i_pack_ma", "I_PACK_mA"),
        ]),
        "balance_p2c": ("balance_p2c", [
            ("date", "Date"), ("hour", "Hour"),
            ("cell_id_inj", "Cell_id_inj"), ("v_injected_mv", "V_injected_mV"),
            ("hour_balancing", "Hour_balancing"),
            ("balancing_status", "Balacing_status"),
            ("i_pack_ma", "I_PACK_mA"),
        ]),
        "cell_params": ("cell_parame", [
            ("date", "Date"), ("hour", "Hour"),
            ("cell_id", "Cell_ID"),
            ("raw_r0_mohm", "Raw_Cell_R0_mOhm"),
            ("filtered_r0_mohm", "Filtered_Cell_R0_mOhm"),
            ("raw_r_mohm", "Raw_Cell_R_mOhm"),
            ("filtered_r_mohm", "Filtered_Cell_R_mOhm"),
            ("raw_c_mf", "Raw_Cell_C_mF"),
            ("filtered_c_mf", "Filtered_Cell_C_mF"),
            ("raw_soh_r_pct", "Raw_Cell_SOH_R_percent"),
            ("r_bol", "RBOL"),
            ("filtered_soh_r_pct", "Filtered_Cell_SOH_R_percent"),
            ("battery_soh_r_pct", "New_Battery_SOH_R_percent"),
            ("battery_soh_c_pct", "New_Battery_SOH_C_percent"),
        ]),
        "recalibration": ("recalibration", [
            ("date", "Date"), ("hour", "Hour"),
            ("cell_id", "Cell_ID"),
            ("v_cell_mv", "V_Cell_mV"),
            ("vt_estim_mv", "Vt_Estim_mV"),
            ("recalibrated_soc_pct", "Recalibrated_SOC_percent"),
            ("initial_soc_pct", "Initial_SOC_percent"),
        ]),
        "soh": ("soh", [
            ("date", "Date"), ("hour", "Hour"),
            ("cell_id", "Cell_ID"),
            ("q_bol_c", "Q_BOL_C"),
            ("calc_raw_q_c", "Calculated_Raw_Q_C"),
            ("filtered_q_c", "Filtered_Q_C"),
            ("initial_soc_pct", "Initial_SOC_percent"),
            ("final_soc_pct", "Final_SOC_percent"),
            ("counted_coulombs", "Counted_Coulombs"),
            ("calc_raw_soh_c_pct", "Calculated_Raw_SOH_C_percent"),
            ("filtered_soh_c_pct", "Filtered_SOH_C_percent"),
            ("measured_v_mv", "Measured_V_mV"),
            ("estimated_vt_mv", "Estimated_Vt_mV"),
            ("calc_voc_mv", "Calculated_VOC_mV"),
            ("calc_raw_q_c_v0", "Calculated_Raw_Q_C_V0"),
            ("initial_v0_mv", "Initial_V0_mV"),
            ("final_estimated_v0_mv", "Final_Estimated_V0_mV"),
        ]),
        "q_sram": ("q_sram", [
            ("date", "Date"), ("hour", "Hour"),
            ("cell_id", "Cell_ID"), ("q", "Q"),
        ]),
        "step_current": ("step_current", [
            ("date", "Date"), ("hour", "Hour"),
            ("cell_id", "Cell_ID"),
            ("voltage_mv", "Voltage_mV"),
            ("current_ma", "Current_mA"),
        ]),
    }

    def _format_csv_value(self, v):
        """Format a DB value for CSV output matching colleague's style."""
        if v is None:
            return ""
        if isinstance(v, float):
            # Spanish decimal: '.' -> ','
            return str(v).replace(".", ",")
        if isinstance(v, int):
            # Cell IDs exported as 'N,0' to match colleague
            return f"{v},0"
        return str(v)

    @Slot(str, str, result="QVariantMap")
    def exportTableCsv(self, table_name: str, output_path: str):
        """Export a single BMS table to a CSV file using colleague's column names.
        `output_path` is the full file path (directory must exist or will be created)."""
        if not self._conn:
            return {"rows": 0, "error": "Database not open"}
        if table_name not in self._CSV_EXPORT_MAP:
            return {"rows": 0, "error": f"Table '{table_name}' not allowed"}
        _, col_map = self._CSV_EXPORT_MAP[table_name]
        try:
            internal_cols = [c[0] for c in col_map]
            exported_cols = [c[1] for c in col_map]
            cur = self._conn.execute(
                f"SELECT {', '.join(internal_cols)} FROM {table_name}"  # noqa: S608
            )
            rows = cur.fetchall()
            os.makedirs(os.path.dirname(output_path) or ".", exist_ok=True)
            with open(output_path, "w", encoding="utf-8", newline="") as f:
                f.write(";".join(exported_cols) + "\n")
                for row in rows:
                    f.write(";".join(self._format_csv_value(v) for v in row) + "\n")
            return {"rows": len(rows), "error": ""}
        except Exception as e:
            return {"rows": 0, "error": str(e)}

    @Slot(str, result=str)
    def fileStemFor(self, table_name: str) -> str:
        """Return colleague-style file stem (no extension) for a given internal table."""
        entry = self._CSV_EXPORT_MAP.get(table_name)
        return entry[0] if entry else table_name

    @Slot("QVariantList", str, result="QVariantMap")
    def exportTablesToFolder(self, tables, output_folder: str):
        """Export a subset of tables to <output_folder>/CSV_tables/ using colleague file names."""
        if not self._conn:
            return {"folder": "", "ok": 0, "rows": 0, "error": "Database not open"}
        try:
            dest = os.path.join(output_folder, "CSV_tables")
            os.makedirs(dest, exist_ok=True)
            ok = 0
            total_rows = 0
            errors = []
            for t in tables:
                t = str(t)
                if t not in self._CSV_EXPORT_MAP:
                    errors.append(f"{t}: not allowed")
                    continue
                file_stem = self._CSV_EXPORT_MAP[t][0]
                out_path = os.path.join(dest, f"{file_stem}.csv")
                r = self.exportTableCsv(t, out_path)
                if r.get("error"):
                    errors.append(f"{t}: {r['error']}")
                else:
                    ok += 1
                    total_rows += int(r.get("rows", 0))
            return {
                "folder": dest,
                "ok": ok,
                "rows": total_rows,
                "error": " | ".join(errors),
            }
        except Exception as e:
            return {"folder": "", "ok": 0, "rows": 0, "error": str(e)}

    @Slot(str, result="QVariantMap")
    def exportAllTables(self, output_folder: str):
        """Export all BMS tables as CSV files in a 'CSV_tables' subfolder of the given path.
        Matches colleague's file naming (balance.csv, cell_parame.csv, etc.)."""
        if not self._conn:
            return {"folder": "", "results": {}, "error": "Database not open"}
        try:
            dest = os.path.join(output_folder, "CSV_tables")
            os.makedirs(dest, exist_ok=True)
            results = {}
            for table_name, (file_stem, _cols) in self._CSV_EXPORT_MAP.items():
                out_path = os.path.join(dest, f"{file_stem}.csv")
                r = self.exportTableCsv(table_name, out_path)
                results[file_stem] = r.get("rows", 0)
                if r.get("error"):
                    return {"folder": dest, "results": results, "error": r["error"]}
            return {"folder": dest, "results": results, "error": ""}
        except Exception as e:
            return {"folder": "", "results": {}, "error": str(e)}
