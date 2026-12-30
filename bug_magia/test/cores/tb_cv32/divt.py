# Author: Luca Balboni, Fondazione Chips-IT
"""divt.py <OLD|NEW> <n>: random fdiv.s/fsqrt.s in a straight line, RTL against fp.py"""
import os, random, sys
import fuzz, gen, fp
from gen import *
os.makedirs(fuzz.T, exist_ok=True)
fp.QUIRK = False
r = random.Random(5); bad = tot = 0; st = {}
for rep in range(int(sys.argv[2])):
    rm = r.choice([0, 0, 1, 2, 3]); u = []; ops = []
    for k in range(60):
        a, b = (r.getrandbits(30) | 0x20000000 for _ in range(2)); sq = r.random() < .3
        u += li(5, a) + li(6, b) + [I(0x73, 0, 5, 0, 1), R(0x53, 7, rm, 5, 0 if sq else 6, (11 if sq else 3) << 2), I(0x73, 8, 2, 0, 1), ST(0x23, 2, 0, 7, 0x100 + 0), I(0x13, 0, 0, 0, 0)]
        # results in memory at 0x9000
        u[-2:] = [0x9 << 12 | 9 << 7 | 0x37, ST(0x23, 2, 9, 7, 8*k), ST(0x23, 2, 9, 8, 8*k + 4)]
        ops.append((a, b, sq))
    m = gen.image([('raw', u)], 1); x, _ = fuzz.rtl(sys.argv[1], m, ['+timeout=100000'], f'd{rep}')
    for k, (a, b, sq) in enumerate(ops):
        e = fp.S.sqrt(a, rm) if sq else fp.S.div(a, b, rm); g = (x[0x2400 + 2*k], x[0x2401 + 2*k]); tot += 1
        w = [0, 1, 3, 2][rm]; h = fp.S.sqrt(a, w) if sq else fp.S.div(a, b, w); q = st.setdefault(('sqrt' if sq else 'div', rm), [0]*4)
        q[0] += 1; q[1] += e[0] != g[0]; q[2] += h[0] != g[0]; q[3] += e[1] != g[1]
        if e != g:
            bad += 1
            if e[0] != g[0] and rm == 0 and sum(q[1] for q in st.values()) < 40: print('sqrt' if sq else 'div ', '%08x %08x rm %d expected %08x %02x got %08x %02x' % (a, b, rm, *e, *g))
print('op, rm: programs, wrong value, wrong value if RDN and RUP are swapped, wrong flags')
for k in sorted(st): print(k, st[k])
