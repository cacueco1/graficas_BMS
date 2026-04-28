"""Dump sample lines around specific event keywords."""
fp = r'C:\Users\joseaar\OneDrive - Cox\Escritorio\Nominal_Cycles_05_02_2026\Logs Moba\[com COM15]  (2026-02-05_093818)  COM15.log'
with open(fp, encoding='utf-8', errors='replace') as f:
    content = f.read()

lines = content.splitlines()
print(f'Total lines in file: {len(lines)}')

keywords = ['Update parameters', 'Obtained new Q']

for kw in keywords:
    print(f'\n========== {kw!r} ==========')
    for i, line in enumerate(lines):
        if kw in line:
            print(f'\n--- At line {i} ---')
            print(f'>>> L{i:6d}: {lines[i]!r}')
            if i+1 < len(lines):
                data_line = lines[i+1]
                # Skip empty/timestamp lines
                j = i+1
                while j < len(lines) and (not lines[j].strip() or lines[j].strip().startswith('[2026')):
                    j += 1
                data_line = lines[j] if j < len(lines) else ''
                print(f'    DATA L{j}: {data_line!r}')
                print(f'    LEN: {len(data_line)} chars')
                parts = data_line.split(';')
                print(f'    SEMICOLONS: {len(parts)-1}, fields: {len(parts)}')
                for k, p in enumerate(parts):
                    print(f'      [{k}] {p!r}')
            break
