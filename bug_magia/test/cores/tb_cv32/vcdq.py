# Author: Luca Balboni, Fondazione Chips-IT
"""vcdq.py <vcd> <t0 ns> <t1 ns> <regex>...: value changes of the signals whose full path matches, one line per instant"""
import re, sys
f, t0, t1 = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]); rx = [re.compile(r) for r in sys.argv[4:]]
sc = []; ids = {}; t = 0; cur = {}; scale = 1e-3
for l in open(f):
    l = l.strip()
    if not l: continue
    if l[0] == '$':
        w = l.split()
        if w[0] == '$scope': sc.append(w[2])
        elif w[0] == '$upscope': sc.pop()
        elif w[0] == '$var':
            n = '.'.join(sc + [w[4]])
            if any(r.search(n) for r in rx): ids.setdefault(w[3], n)
    elif l[0] == '#':
        nt = int(l[1:]) * scale
        if cur and t0 <= t <= t1: print('%.0f' % t, ' '.join('%s=%s' % (ids[k].split('.')[-1] if len(sys.argv) < 99 else ids[k], v) for k, v in cur.items()))
        t = nt
        if t > t1: break
        cur = {} if t > t0 else cur
    else:
        if l[0] in 'bB': v, k = l[1:].split(); v = hex(int(v, 2)) if set(v) <= {'0', '1'} else v
        elif l[0] in '01xz': v, k = l[0], l[1:]
        else: continue
        if k in ids: cur[k] = v
if t0 < 0: print('\n'.join(ids.values()))
