import os
folder = r'C:\Users\joseaar\OneDrive - Cox\Escritorio\Nominal_Cycles_05_02_2026\Logs Moba'
keys = ['Update parameters', 'C2C established', 'P2C established', 'RECALIBRATION',
        'Obtained new Q', 'Write new Q on SRAM', 'Cell_Id;Voltage(mV);Current(mA)',
        'INFO MAIN: State', 'INFO MAIN: Setting BALANCE']
for f in sorted(os.listdir(folder)):
    fp = os.path.join(folder, f)
    size = os.path.getsize(fp)
    with open(fp, encoding='utf-8', errors='replace') as fh:
        c = fh.read()
    print(f'\n{size//1024:>6} KB  {f}')
    for k in keys:
        print(f'   {k!r:50s} : {c.count(k)}')
