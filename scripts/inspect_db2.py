import sqlite3
DB = r"C:\Users\joseaar\OneDrive - Cox\Escritorio\Nominal_Cycles_05_02_2026\bms_life_extension_2025.db"
c = sqlite3.connect(DB)

print("REPORTS (com15 / soh / balance / cell_parame / etc):")
for r in c.execute("SELECT * FROM reports"): print(" ", r)
print()
print("REPORTS_STEPCURRENT:")
for r in c.execute("SELECT * FROM reports_stepcurrent"): print(" ", r)

print()
print("=" * 70)
print("DATE RANGES per table")
print("=" * 70)
tables = [
    ("balance", "Date", "Hour"),
    ("balance_p2c", "Date", "Hour"),
    ("cell_parame", "Date", "Hour"),
    ("q_sram", "Date", "Hour"),
    ("recalibration", "Date", "Hour"),
    ("soh", "Date", "Hour"),
    ("step_current", "Date", "Hour"),
]
for t, d, h in tables:
    try:
        mn_d, mn_h = c.execute(f"SELECT MIN({d}), MIN({h}) FROM {t}").fetchone()
        mx_d, mx_h = c.execute(f"SELECT MAX({d}), MAX({h}) FROM {t}").fetchone()
        n = c.execute(f"SELECT COUNT(*) FROM {t}").fetchone()[0]
        ndist = c.execute(f"SELECT COUNT(DISTINCT {d}) FROM {t}").fetchone()[0]
        print(f"  {t:16} rows={n:>8}  distinct_dates={ndist:>4}   {mn_d} {mn_h}  →  {mx_d} {mx_h}")
    except Exception as e:
        print(f"  {t}: ERR {e}")

print()
print("=" * 70)
print("DISTINCT DATES IN soh (first/last 15):")
print("=" * 70)
dates = [r[0] for r in c.execute("SELECT DISTINCT Date FROM soh ORDER BY Date")]
print(f"  Total distinct days: {len(dates)}")
print(f"  First 15: {dates[:15]}")
print(f"  Last  15: {dates[-15:]}")

print()
print("ROWS per day (soh, top 20):")
for row in c.execute("SELECT Date, COUNT(*) FROM soh GROUP BY Date ORDER BY Date"):
    print(f"   {row[0]:>14}  {row[1]}")

print()
print("DISTINCT Cell_IDs in soh:")
for r in c.execute("SELECT DISTINCT Cell_ID FROM soh ORDER BY Cell_ID"):
    print("  ", r[0])
