"""Parse large COM15/COM14 logs into a test DB and verify row counts."""
import os, sys, time, shutil
sys.path.insert(0, 'src')
from managers.bms_manager import BmsManager

FOLDER = r'C:\Users\joseaar\OneDrive - Cox\Escritorio\Nominal_Cycles_05_02_2026\Logs Moba'
DB_PATH = r'c:\Users\joseaar\OneDrive - Cox\Escritorio\graficas\logs\bms_nominal_test.db'

# Reset DB for clean run
if os.path.exists(DB_PATH):
    os.remove(DB_PATH)
    for suffix in ('-wal', '-shm'):
        p = DB_PATH + suffix
        if os.path.exists(p):
            os.remove(p)

bm = BmsManager()
bm.openDatabase(DB_PATH)

# Expected hits (from inspect_logs.py)
EXPECTED_COM15_BIG = {
    'cell_params':   1419,
    'balance_c2c':   3012,
    'balance_p2c':    214,
    'recalibration':  456,
    'soh':           4537,
    'q_sram':         263,
}
EXPECTED_COM14_BIG_STEP = 1752  # number of Cell_Id;Voltage blocks, actual rows much higher

logs = sorted(os.listdir(FOLDER))
print('Files found:')
for f in logs:
    print(f'  {os.path.getsize(os.path.join(FOLDER,f))//1024:>6} KB  {f}')

# Process all COM15 logs first, then COM14
for f in logs:
    if 'COM15' in f:
        fp = os.path.join(FOLDER, f)
        print(f'\n--- Parsing COM15: {f} ---')
        t0 = time.time()
        r = bm.parseCom15(fp)
        dt = time.time() - t0
        print(f'  result: rows={r["rows"]}  error={r["error"]!r}  ({dt:.1f}s)')

for f in logs:
    if 'COM14' in f:
        fp = os.path.join(FOLDER, f)
        print(f'\n--- Parsing COM14: {f} ---')
        t0 = time.time()
        r = bm.parseCom14(fp)
        dt = time.time() - t0
        print(f'  result: rows={r["rows"]}  error={r["error"]!r}  ({dt:.1f}s)')

# Verify counts in DB
import sqlite3
conn = sqlite3.connect(DB_PATH)
print('\n=== DB ROW COUNTS ===')
for tbl in ['reports','cell_params','balance_c2c','balance_p2c','recalibration','soh','q_sram','step_current','system_states']:
    try:
        n = conn.execute(f'SELECT COUNT(*) FROM {tbl}').fetchone()[0]
        exp = EXPECTED_COM15_BIG.get(tbl, None)
        flag = ''
        if exp is not None:
            flag = ' ✓' if n == exp else f' ✗ (expected {exp})'
        print(f'  {tbl:20s}: {n:>6}{flag}')
    except Exception as e:
        print(f'  {tbl}: ERROR {e}')

# Show samples
print('\n=== SAMPLE ROWS ===')
for tbl in ['cell_params','soh','balance_c2c','recalibration','step_current']:
    try:
        cur = conn.execute(f'SELECT * FROM {tbl} LIMIT 2')
        cols = [d[0] for d in cur.description]
        rows = cur.fetchall()
        print(f'\n{tbl} ({len(cols)} cols):')
        print(f'  cols: {cols}')
        for r in rows:
            print(f'  {r}')
    except Exception as e:
        print(f'{tbl}: ERROR {e}')
conn.close()
