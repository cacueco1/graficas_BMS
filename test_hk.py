import sys, json, os
sys.path.insert(0, '.')
from src.managers.settings_manager import SettingsManager
from src.managers.graph_manager import GraphManager

sm = SettingsManager('data')
gm = GraphManager(sm, 'logs')

g1553 = None
for gid, m in gm._meta.items():
    if m.get('format') == '1553':
        g1553 = gid
        print(f"Found: {gid} -> {m.get('name','')}")
        print(f"  file: {m.get('log_file','')}")
        break

if not g1553:
    print("No 1553 graph"); sys.exit(1)

result = gm.analyze1553(g1553)
print(f"hk_count={result.get('hk_count',0)}, total={result.get('total_records',0)}")

# Check cache
cache = gm._1553_cache
hk_idx = cache.get('hk_indices', [])
print(f"hk_indices length: {len(hk_idx)}")
if len(hk_idx) > 3:
    print(f"First 3 hk record indices: {hk_idx[:3]}")
    for ri in hk_idx[:3]:
        r = cache['records'][ri]
        print(f"  rec[{ri}] num={r.get('num')} words_int={r.get('words_int',[])} cw={r.get('cw')}")

# Get snapshots
for idx in [0, 1, 2, min(100, len(hk_idx)-1)]:
    if idx >= len(hk_idx):
        continue
    snap = gm.getHKSnapshot(g1553, idx)
    fields = snap.get('fields', [])
    if fields:
        summary = " | ".join(f"{f['name']}={f['value']}" for f in fields[:5])
        print(f"HK[{idx}] rec#{snap['record']} t={snap['time_str']}: {summary}")
    else:
        print(f"HK[{idx}]: empty fields")

# Count how many HK records have DIFFERENT data from previous
print("\n--- Checking unique HK data snapshots ---")
prev_words = None
change_count = 0
change_indices = []
records = cache['records']
for i, ri in enumerate(hk_idx):
    w = tuple(records[ri].get('words_int', []))
    if w != prev_words:
        change_count += 1
        change_indices.append(i)
        prev_words = w
print(f"Total HK unique states: {change_count} out of {len(hk_idx)} records")
print(f"Change indices (first 20): {change_indices[:20]}")

# Show snapshots at change points
for ci in change_indices[:8]:
    snap = gm.getHKSnapshot(g1553, ci)
    fields = snap.get('fields', [])
    vals = " | ".join(f"{f['name']}={f['value']}" for f in fields if f['type'] != 'flag' or f['value'] == 'YES')
    print(f"  Change at HK[{ci}] rec#{snap['record']} t={snap['time_str']}: {vals[:120]}")
