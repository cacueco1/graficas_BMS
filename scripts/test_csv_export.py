"""Test the new exportAllTables function."""
import os, sys
sys.path.insert(0, 'src')
from managers.bms_manager import BmsManager

DB = r'c:\Users\joseaar\OneDrive - Cox\Escritorio\graficas\logs\bms_nominal_test.db'
OUT = r'c:\Users\joseaar\OneDrive - Cox\Escritorio\graficas\test_csv_export'

# Clean previous
import shutil
if os.path.exists(OUT):
    shutil.rmtree(OUT)

bm = BmsManager()
bm.openDatabase(DB)

r = bm.exportAllTables(OUT)
print('Result:', r)

# List output
out_dir = r.get('folder', '')
if os.path.exists(out_dir):
    for f in sorted(os.listdir(out_dir)):
        fp = os.path.join(out_dir, f)
        sz = os.path.getsize(fp) // 1024
        with open(fp, encoding='utf-8', errors='replace') as fh:
            nlines = sum(1 for _ in fh)
        print(f'  {f:25s} {sz:>6} KB  {nlines} lines')

# Show first 2 lines of balance.csv to compare with colleague's format
print('\n--- our balance.csv ---')
with open(os.path.join(out_dir, 'balance.csv'), encoding='utf-8') as f:
    for i, line in enumerate(f):
        if i >= 3: break
        print(repr(line[:200]))

print('\n--- colleague balance.csv ---')
with open(r"C:\Users\joseaar\OneDrive - Cox\Escritorio\Nominal_Cycles_05_02_2026\CSV_tables\balance.csv", encoding='utf-8') as f:
    for i, line in enumerate(f):
        if i >= 3: break
        print(repr(line[:200]))
