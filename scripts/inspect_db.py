import sqlite3, sys, os
DB = r"C:\Users\joseaar\OneDrive - Cox\Escritorio\Nominal_Cycles_05_02_2026\bms_life_extension_2025.db"
c = sqlite3.connect(DB)
print("=" * 70)
print("TABLES / VIEWS")
print("=" * 70)
for name, typ in c.execute("SELECT name,type FROM sqlite_master WHERE type IN ('table','view') ORDER BY name"):
    try:
        n = c.execute(f"SELECT COUNT(*) FROM '{name}'").fetchone()[0]
    except Exception as e:
        n = f"ERR {e}"
    print(f"  {typ:6}  {name:40}  rows={n}")

print()
print("=" * 70)
print("SCHEMAS")
print("=" * 70)
for (sql,) in c.execute("SELECT sql FROM sqlite_master WHERE type='table' AND sql IS NOT NULL ORDER BY name"):
    print(sql)
    print("-" * 70)
