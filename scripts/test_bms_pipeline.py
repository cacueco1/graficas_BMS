#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Diagnóstico completo del pipeline BMS:
1. findCandidateLogs
2. openDatabase / parseCom15 / parseCom14
3. queries de análisis
"""
import sys, os

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

# ── Mock mínimo de Qt para poder importar BmsManager sin UI ──
from unittest.mock import MagicMock, patch

class _FakeSignal:
    def __init__(self, *a, **k): pass
    def emit(self, *a, **k): pass
    def connect(self, *a, **k): pass

class _FakeQObject:
    def __init__(self, parent=None): pass

def _fake_slot(*a, **k):
    return lambda f: f

fake_qtcore = MagicMock()
fake_qtcore.QObject = _FakeQObject
fake_qtcore.Signal = lambda *a, **k: _FakeSignal()
fake_qtcore.Slot = _fake_slot

with patch.dict("sys.modules", {
    "PySide6":        MagicMock(),
    "PySide6.QtCore": fake_qtcore,
}):
    from src.managers.bms_manager import BmsManager

# ───────────────────────────────────────────────
LOG_DIR  = os.path.join(os.path.dirname(__file__), "..", "logs - copia")
DB_PATH  = os.path.join(LOG_DIR, "bms_test_diag.db")
COM15_LOG = None
COM14_LOG = None

# ── Busca los logs ──
for f in os.listdir(LOG_DIR):
    fl = f.lower()
    if "com15" in fl and f.endswith(".log"):
        COM15_LOG = os.path.join(LOG_DIR, f)
    if "com14" in fl and f.endswith(".log"):
        COM14_LOG = os.path.join(LOG_DIR, f)

print("=" * 60)
print("LOGS ENCONTRADOS")
print(f"  COM15 : {COM15_LOG or 'NO ENCONTRADO'}")
print(f"  COM14 : {COM14_LOG or 'NO ENCONTRADO'}")
print()

# ── Instancia y base de datos ──
mgr = BmsManager()
# BmsManager tiene señales mockeadas; evitar llamadas reales a emit
mgr.parseProgress = MagicMock()
mgr.parseProgress.emit = print

print("PASO 1 — openDatabase")
ok = mgr.openDatabase(DB_PATH)
print(f"  openDatabase({os.path.basename(DB_PATH)}) -> {ok}")
print()

# ── findCandidateLogs ──
print("PASO 2 — findCandidateLogs")
candidates = mgr.findCandidateLogs(LOG_DIR)
print(f"  Candidatos encontrados: {len(candidates)}")
for c in candidates:
    print(f"    {c['name']}  tipo={c['com_type']}  ya_procesado={c['processed']}")
print()

# ── Parseo COM15 ──
if COM15_LOG:
    print("PASO 3 — parseCom15")
    result = mgr.parseCom15(COM15_LOG)
    print(f"  resultado: {result}")
    print()

# ── Parseo COM14 ──
if COM14_LOG:
    print("PASO 4 — parseCom14")
    result = mgr.parseCom14(COM14_LOG)
    print(f"  resultado: {result}")
    print()

# ── Conteo de filas por tabla ──
import sqlite3
print("PASO 5 — Conteo de filas en tablas")
con = sqlite3.connect(DB_PATH)
for table in ["reports", "cell_params", "soh", "balance_c2c", "balance_p2c",
              "recalibration", "q_sram", "step_current"]:
    try:
        n = con.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
        print(f"  {table:20s}: {n} filas")
    except Exception as e:
        print(f"  {table:20s}: ERROR — {e}")
con.close()
print()

# ── Queries de análisis ──
print("PASO 6 — Queries de análisis")

def check(name, result):
    if result is None:
        print(f"  {name}: None (error)")
        return
    err = result.get("error", "")
    if err:
        print(f"  {name}: ERROR — {err}")
        return
    # cuenta puntos de datos
    total = 0
    for k, v in result.items():
        if isinstance(v, list):
            total += len(v)
            for item in v:
                if isinstance(item, dict) and "y" in item:
                    total += len(item.get("y", []))
    print(f"  {name}: OK  (claves={list(result.keys())}, items~{total})")

check("querySohBattery",          mgr.querySohBattery())
check("querySohPerCell(1-8)",     mgr.querySohPerCell("1-8"))
check("queryRR0ByCell(1-8)",      mgr.queryRR0ByCell("1-8"))
check("queryEocEodSeries(1-8)",   mgr.queryEocEodSeries("1-8"))
check("querySocEocEodSeries(1-8)",mgr.querySocEocEodSeries("1-8"))
check("queryQPerCell(1-8)",       mgr.queryQPerCell("1-8"))
check("queryBalancingHistogram",  mgr.queryBalancingHistogram())
check("queryRecalibration(1-8)",  mgr.queryRecalibration("1-8"))

print()
print("=" * 60)
print(f"Base de datos de diagnóstico: {DB_PATH}")
print("Diagnóstico completado.")
