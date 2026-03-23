"""Analyze battery module raw words from the RAW file."""
import os

raw_path = None
for f in os.listdir('logs'):
    if f.endswith('.RAW'):
        raw_path = os.path.join('logs', f)
        break
print(f'File: {raw_path}')

with open(raw_path, 'r', encoding='utf-8') as fh:
    fh.readline(); fh.readline(); fh.readline()

    cycle = {}
    found = False
    for line in fh:
        cols = line.rstrip().split('\t')
        if len(cols) < 12:
            continue
        cwd1 = int(cols[7], 16)
        sa = (cwd1 >> 5) & 0x1F
        tr = (cwd1 >> 10) & 1
        dc = int(cols[5], 16)
        if tr == 1 and sa in (15, 16, 17, 18):
            words = [int(cols[12+j], 16) for j in range(min(dc, 32)) if 12+j < len(cols)]
            if sa == 15 and words and (words[0] & 0xFF) == 0x13:
                cycle = {15: words}
            elif cycle and sa in (16, 17, 18) and sa not in cycle:
                cycle[sa] = words
            if len(cycle) == 4:
                found = True
                break

if not found:
    print('No complete cycle found')
    exit()

# Print raw words per SA
for sa in (15, 16, 17, 18):
    w = cycle[sa]
    print(f'\nSA{sa} T: {len(w)} words')
    for i, v in enumerate(w):
        hi = (v >> 8) & 0xFF
        lo = v & 0xFF
        print(f'  [{i:2d}] 0x{v:04X} ({v:5d})  hi=0x{hi:02X}({hi:3d}) lo=0x{lo:02X}({lo:3d})')

# Assemble payload (skip code word from SA15)
payload = cycle[15][1:] + cycle[16] + cycle[17] + cycle[18]
print(f'\nAssembled payload: {len(payload)} words')

# Extract 5 words per module
print('\n=== MODULES: 5 words/module ===')
hdr = f'{"Mod":>3s} | {"W0 (hex/dec)":>16s} | {"W1 (hex/dec)":>16s} | {"W2 (hex/dec)":>16s} | {"W3 (hex/dec)":>16s} | {"W4 (hex/dec)":>16s}'
print(hdr)
print('-' * len(hdr))
for m in range(24):
    off = m * 5
    if off + 5 > len(payload):
        print(f' Module {m+1}: INCOMPLETE (offset {off}, payload len {len(payload)})')
        break
    ws = payload[off:off+5]
    print(f'{m+1:3d} | 0x{ws[0]:04X} ({ws[0]:5d}) | 0x{ws[1]:04X} ({ws[1]:5d}) | 0x{ws[2]:04X} ({ws[2]:5d}) | 0x{ws[3]:04X} ({ws[3]:5d}) | 0x{ws[4]:04X} ({ws[4]:5d})')

# Now try ALL interpretations for Module 1
print('\n=== MODULE 1 INTERPRETATION ===')
ws = payload[0:5]
for i, v in enumerate(ws):
    hi = (v >> 8) & 0xFF
    lo = v & 0xFF
    print(f'\nWord {i}: 0x{v:04X} ({v})')
    print(f'  As Voltage (x0.5 mV):    {v * 0.5:.1f} mV = {v * 0.5 / 1000:.3f} V')
    print(f'  As Current (x0.5-16384): {v * 0.5 - 16384:.1f} mA')
    print(f'  As Temp (raw-19500)/0.65:{(v - 19500) / 0.65:.2f} C')
    print(f'  As SoC hi (x0.5):        {hi * 0.5:.1f} %')
    print(f'  As SoH lo (x0.5):        {lo * 0.5:.1f} %')

# Check consistency: all modules W0 should be similar (voltage ~30V)
print('\n=== CONSISTENCY CHECK: W0 across all 24 modules ===')
for m in range(24):
    off = m * 5
    if off >= len(payload):
        break
    v = payload[off]
    print(f'  M{m+1:02d} W0=0x{v:04X} asVoltage={v*0.5:.1f}mV ({v*0.5/1000:.3f}V)  asCurrent={v*0.5-16384:.1f}mA  asTemp={(v-19500)/0.65:.1f}C')

print('\n=== CONSISTENCY CHECK: W1 across all 24 modules ===')
for m in range(24):
    off = m * 5 + 1
    if off >= len(payload):
        break
    v = payload[off]
    print(f'  M{m+1:02d} W1=0x{v:04X} asVoltage={v*0.5:.1f}mV ({v*0.5/1000:.3f}V)  asCurrent={v*0.5-16384:.1f}mA  asTemp={(v-19500)/0.65:.1f}C')

print('\n=== CONSISTENCY CHECK: W2 across all 24 modules ===')
for m in range(24):
    off = m * 5 + 2
    if off >= len(payload):
        break
    v = payload[off]
    print(f'  M{m+1:02d} W2=0x{v:04X} asVoltage={v*0.5:.1f}mV ({v*0.5/1000:.3f}V)  asCurrent={v*0.5-16384:.1f}mA  asTemp={(v-19500)/0.65:.1f}C')

print('\n=== CONSISTENCY CHECK: W3 across all 24 modules ===')
for m in range(24):
    off = m * 5 + 3
    if off >= len(payload):
        break
    v = payload[off]
    hi = (v >> 8) & 0xFF
    lo = v & 0xFF
    print(f'  M{m+1:02d} W3=0x{v:04X}  hi={hi}(asSoC={hi*0.5:.1f}%) lo={lo}(asSoH={lo*0.5:.1f}%)')

print('\n=== CONSISTENCY CHECK: W4 across all 24 modules ===')
for m in range(24):
    off = m * 5 + 4
    if off >= len(payload):
        break
    v = payload[off]
    hi = (v >> 8) & 0xFF
    lo = v & 0xFF
    print(f'  M{m+1:02d} W4=0x{v:04X}  hi={hi} lo={lo}')
