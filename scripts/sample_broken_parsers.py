"""Sample actual log lines for broken parsers."""
fp = r'C:\Users\joseaar\OneDrive - Cox\Escritorio\Nominal_Cycles_05_02_2026\Logs Moba\[com COM15]  (2026-02-05_093818)  COM15.log'

with open(fp, encoding='utf-8', errors='replace') as f:
    content = f.read()
lines = content.split('\n')

def show_context(keyword, n=15, label=''):
    print(f'\n========== {label or keyword} ==========')
    found = 0
    for i, ln in enumerate(lines):
        if keyword in ln:
            found += 1
            if found > 2:
                break
            print(f'\n--- Match #{found} at line {i} ---')
            for j in range(max(0, i - 1), min(len(lines), i + n)):
                marker = '>> ' if j == i else '   '
                print(f'{marker}{j}: {lines[j][:200]}')

show_context('Update parameters', n=20, label='cell_params (Update parameters)')
show_context('Obtained new Q', n=25, label='soh (Obtained new Q)')
show_context('Write new Q on SRAM', n=5, label='q_sram (Write new Q on SRAM)')
