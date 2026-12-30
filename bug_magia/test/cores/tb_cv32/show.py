# Author: Luca Balboni, Fondazione Chips-IT
"""show.py <OLD|NEW> <seed> [fuzz options] [tail=N]: shrink one program, print the RTL trace and the model trace"""
import os, sys, random
import fuzz, gen, iss
os.makedirs(fuzz.T, exist_ok=True)
v, seed = sys.argv[1], int(sys.argv[2]); o = dict(x.split('=', 1) for x in sys.argv[3:])
_, d, u, a = fuzz.one((v, seed, o)); irq = 'irq' in o or 'dbg' in o
print(d[:6] if d else d); print(u); print(a)
if d:
    m = gen.image(u, seed, irq); s = iss.ISS(m); s.trace = []; s.run(0x1000, 60000)
    _, t = fuzz.rtl(v + ('_vcd' if 'vcd' in o else ''), m, a + ['+timeout=%d' % (s.n*60 + 20000)], 'show', ['+trace'] + ([f'+vcd={o["vcd"]}'] if 'vcd' in o else []))
    t = t.splitlines(); i = next((k for k, l in enumerate(t) if 'ID 0000110c' in l or 'ID 00001110' in l), 0); n = int(o.get('tail', 60))
    print('\n'.join(t[i:i+n]))
    if len(t) > i + n: print('...'); print('\n'.join(t[-12:]))
    print('model'); p = None
    k = [j for j, (pc, x) in enumerate(s.trace) if pc >= 0x1110]
    for pc, x in s.trace[k[0]-1 if k else 0:][:n]:
        print('%08x' % pc, ' '.join('x%d=%08x' % (j, x[j]) for j in range(32) if p and p[j] != x[j])); p = x
