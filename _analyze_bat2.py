"""Compare 4 vs 5 words per module mapping."""
import os

raw_path = None
for f in os.listdir('logs'):
    if f.endswith('.RAW') and 'XLS' not in f:
        raw_path = os.path.join('logs', f)
        break

with open(raw_path, 'r', encoding='utf-8') as fh:
    fh.readline(); fh.readline(); fh.readline()
    cycle = {}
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
                break

payload = cycle[15][1:] + cycle[16] + cycle[17] + cycle[18]
print(f'Payload: {len(payload)} words')

# SA18 ends with 7 zero words (padding)
# Actual data payload = 127 - 7 padding = 120 words  
# 120 / 24 = 5.0 words/module (with padding)
# But: 24 * 4 = 96 + 1 code word = 97 data words. Total SA15(32) + SA16(32) + SA17(32) + SA18(32) = 128 - 1 code = 127
# 24 * 5 = 120 + 2 padding + 5 unused = 127. With the 7 zeros at end: 120 data + 7 pad = 127

# Check how many trailing zeros
trailing = 0
for i in range(len(payload)-1, -1, -1):
    if payload[i] == 0:
        trailing += 1
    else:
        break
print(f'Trailing zeros: {trailing}')
print(f'Non-zero payload: {len(payload) - trailing} words')
print(f'Non-zero / 24 modules = {(len(payload) - trailing) / 24:.2f} words/module')

# With 5 wpm: 24 * 5 = 120, and 127-120 = 7 padding zeros. Checks out!

print('\n\n========== 5 WORDS PER MODULE ==========')
print(f'{"M":>3} {"W0":>10} {"W1":>10} {"W2":>10} {"W3":>10} {"W4":>10}  | {"Voltage":>10} {"Current":>10} {"Temp":>8} {"SoC":>6} {"SoH":>6}')
print('-' * 110)
for m in range(24):
    off = m * 5
    if off + 5 > len(payload):
        print(f' M{m+1}: INCOMPLETE')
        continue
    ws = payload[off:off+5]
    v_mv = ws[0] * 0.5
    i_ma = ws[1] * 0.5 - 16384
    t_c = (ws[2] - 19500) / 0.65
    soc = ((ws[3] >> 8) & 0xFF) * 0.5
    soh = (ws[3] & 0xFF) * 0.5
    print(f'{m+1:3d} 0x{ws[0]:04X}    0x{ws[1]:04X}    0x{ws[2]:04X}    0x{ws[3]:04X}    0x{ws[4]:04X}  | {v_mv:8.1f}mV {i_ma:8.1f}mA {t_c:6.1f}C {soc:5.1f}% {soh:5.1f}%')

# Now check with LATE cycle to see evolution  
print('\n\n========== SEARCHING FOR LATE CYCLE (last 10% of file) ==========')
with open(raw_path, 'r', encoding='utf-8') as fh:
    all_lines = fh.readlines()

total_data = len(all_lines) - 3
start_search = int(total_data * 0.95)

cycle2 = {}
for idx in range(start_search, total_data):
    line = all_lines[idx + 3]  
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
            cycle2 = {15: words}
        elif cycle2 and sa in (16, 17, 18) and sa not in cycle2:
            cycle2[sa] = words
        if len(cycle2) == 4:
            break

if len(cycle2) == 4:
    payload2 = cycle2[15][1:] + cycle2[16] + cycle2[17] + cycle2[18]
    print(f'\nLATE CYCLE payload: {len(payload2)} words')
    print(f'{"M":>3} {"W0":>10} {"W1":>10} {"W2":>10} {"W3":>10} {"W4":>10}  | {"Voltage":>10} {"Current":>10} {"Temp":>8} {"SoC":>6} {"SoH":>6}')
    print('-' * 110)
    for m in range(24):
        off = m * 5
        if off + 5 > len(payload2):
            print(f' M{m+1}: INCOMPLETE')
            continue
        ws = payload2[off:off+5]
        v_mv = ws[0] * 0.5
        i_ma = ws[1] * 0.5 - 16384
        t_c = (ws[2] - 19500) / 0.65
        soc = ((ws[3] >> 8) & 0xFF) * 0.5
        soh = (ws[3] & 0xFF) * 0.5
        print(f'{m+1:3d} 0x{ws[0]:04X}    0x{ws[1]:04X}    0x{ws[2]:04X}    0x{ws[3]:04X}    0x{ws[4]:04X}  | {v_mv:8.1f}mV {i_ma:8.1f}mA {t_c:6.1f}C {soc:5.1f}% {soh:5.1f}%')
    
    # Compare first and last for evolution
    print('\n\n========== EVOLUTION FIRST vs LAST ==========')
    print('M01 voltage:  first={:.1f}mV  last={:.1f}mV  delta={:.1f}mV'.format(
        payload[0]*0.5, payload2[0]*0.5, payload2[0]*0.5 - payload[0]*0.5))
    print('M01 current:  first={:.1f}mA  last={:.1f}mA'.format(
        payload[1]*0.5-16384, payload2[1]*0.5-16384))
    print('M01 temp:     first={:.1f}C   last={:.1f}C'.format(
        (payload[2]-19500)/0.65, (payload2[2]-19500)/0.65))
    
    w3_f = (payload[3] >> 8) & 0xFF
    w3_l = (payload2[3] >> 8) & 0xFF
    print('M01 SoC(hi):  first={:.1f}%   last={:.1f}%'.format(w3_f*0.5, w3_l*0.5))
