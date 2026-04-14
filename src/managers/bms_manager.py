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
from PySide6.QtCore import QObject, Signal, Slot


_SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS reports (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT UNIQUE NOT NULL,
    com_type TEXT NOT NULL,
    processed_at TEXT NOT NULL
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
    filtered_soh_r_pct REAL,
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
"""


class BmsManager(QObject):
    """Manages BMS SQLite database and COM14/COM15 log parsing."""

    parseStarted = Signal()
    parseProgress = Signal(str)       # status message
    parseFinished = Signal(int, str)  # rows_inserted, error
    dbChanged = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._conn = None
        self._db_path = ""

    # ── Database lifecycle ──

    @Slot(str)
    def openDatabase(self, db_path: str):
        """Open or create BMS database at the given path."""
        self.closeDatabase()
        self._db_path = db_path
        os.makedirs(os.path.dirname(db_path) or ".", exist_ok=True)
        self._conn = sqlite3.connect(db_path)
        self._conn.execute("PRAGMA journal_mode=WAL")
        self._conn.execute("PRAGMA foreign_keys=ON")
        self._conn.executescript(_SCHEMA_SQL)
        self._conn.commit()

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

    # ── Report tracking ──

    def _report_exists(self, name: str, com_type: str) -> bool:
        cur = self._conn.execute(
            "SELECT 1 FROM reports WHERE name = ? AND com_type = ?",
            (name, com_type),
        )
        return cur.fetchone() is not None

    def _insert_report(self, name: str, com_type: str) -> int:
        cur = self._conn.execute(
            "INSERT INTO reports (name, com_type, processed_at) VALUES (?, ?, ?)",
            (name, com_type, datetime.now().isoformat()),
        )
        self._conn.commit()
        return cur.lastrowid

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

                i += 1

            self._conn.commit()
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

            i = 0
            while i < len(lines):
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
                i += 1

            if rows:
                self._conn.executemany(
                    "INSERT INTO step_current (report_id, date, hour, cell_id, voltage_mv, current_ma) "
                    "VALUES (?, ?, ?, ?, ?, ?)",
                    rows,
                )
                self._conn.commit()

            total = len(rows)
            self.parseProgress.emit(f"COM14: {total} registros insertados")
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
        v_diff = float(v_sink) - float(v_inj) if v_inj and v_sink else 0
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
        if idx + 1 >= len(lines):
            return 0
        parts = lines[idx + 1].split(";", 24)
        if len(parts) < 24:
            return 0

        date = times[min(idx + 1, len(times) - 1)]
        hour = hours[min(idx + 1, len(hours) - 1)]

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
        if idx + 1 >= len(lines):
            return 0
        parts = lines[idx + 1].split(";", 10)
        if len(parts) < 10:
            return 0

        date = times[min(idx + 1, len(times) - 1)]
        hour = hours[min(idx + 1, len(hours) - 1)]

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
        if idx + 1 >= len(lines):
            return 0
        parts = lines[idx + 1].split(";", 18)
        if len(parts) < 18:
            return 0

        date = times[min(idx + 1, len(times) - 1)]
        hour = hours[min(idx + 1, len(hours) - 1)]

        def c(i):
            return parts[i].strip().replace("\n", "")

        # Look for Q V0 method data
        qv0 = [None] * 6  # measured_v, vt, voc, q_raw_v0, v0_init, v0_final
        for n in range(2, min(10, len(lines) - idx)):
            if "Q V0 method Parameters" in lines[idx + n]:
                if idx + n + 1 < len(lines):
                    qv_parts = lines[idx + n + 1].split(";", 14)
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
        """Parse 'Write new Q on SRAM' data."""
        count = 0
        n = 1
        while idx + n < len(lines) and idx + n < len(hours):
            if hours[idx + n] != hours[idx]:
                break
            parts = lines[idx + n].split(";", 4)
            if len(parts) >= 4:
                self._conn.execute(
                    "INSERT INTO q_sram (report_id, date, hour, cell_id, q) "
                    "VALUES (?, ?, ?, ?, ?)",
                    (report_id, times[idx + n], hours[idx + n],
                     parts[1].strip(), parts[3].strip().replace("\n", "")),
                )
                count += 1
            n += 1
        return count

    # ── Query methods for charts ──

    @Slot(result="QVariantList")
    def getTableList(self):
        """Return list of available BMS data tables."""
        return [
            "balance_c2c", "balance_p2c", "cell_params",
            "recalibration", "soh", "q_sram", "step_current",
        ]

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
    def exportTableCsv(self, table_name: str, output_path: str):
        """Export a BMS table to semicolon-separated CSV."""
        if not self._conn:
            return {"error": "Database not open"}
        allowed = {
            "balance_c2c", "balance_p2c", "cell_params",
            "recalibration", "soh", "q_sram", "step_current",
        }
        if table_name not in allowed:
            return {"error": f"Table '{table_name}' not allowed"}
        try:
            cur = self._conn.execute(f"SELECT * FROM {table_name}")  # noqa: S608
            columns = [d[0] for d in cur.description]
            rows = cur.fetchall()
            os.makedirs(os.path.dirname(output_path) or ".", exist_ok=True)
            with open(output_path, "w", encoding="utf-8") as f:
                f.write(";".join(columns) + "\n")
                for row in rows:
                    f.write(";".join(
                        str(v).replace(".", ",") if isinstance(v, float) else str(v or "")
                        for v in row
                    ) + "\n")
            return {"rows": len(rows), "error": ""}
        except Exception as e:
            return {"error": str(e)}
