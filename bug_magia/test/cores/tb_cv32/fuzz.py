# Author: Luca Balboni, Fondazione Chips-IT
"""fuzz.py <OLD|NEW> <first seed> <programs> [on=class,class] [irq=1] [dbg=1] [n=units] [keep=1]: random programs, RTL against iss.py"""
import os, random, subprocess, sys
from multiprocessing import Pool
import gen, iss
D = os.path.dirname(os.path.abspath(__file__)); T = os.environ.get('TMPDIR', '/tmp') + '/cvf'
SKIP = set(range(0x400 >> 2, 0x420 >> 2)) | set(range(0x430 >> 2, 0x43C >> 2)) | {0x440 >> 2}


def model(m):
    s = iss.ISS(m); ok = s.run(0x1000, 60000)
    return s if ok else None


def rtl(v, m, args, tag, extra=()):
    h = f'{T}/{tag}'
    with open(h + '.hex', 'w') as f: f.write('\n'.join('%08x' % w for w in m))
    o = subprocess.run([f'{D}/obj_{v}/Vtb', f'+hex={h}.hex', f'+dump={h}.out', *args, *extra], capture_output=True, text=True).stdout
    if 'DONE' not in o: return None, o
    return [int(l, 16) for l in open(h + '.out') if l[0] not in '/@'], o


def diff(s, r):
    if r is None: return ['hang']
    g = [int.from_bytes(s.mem[i:i+4], 'little') for i in range(0, 0x20000, 4)]
    return ['%05x model %08x rtl %08x' % (4*i, a, b) for i, (a, b) in enumerate(zip(g, r)) if a != b and i not in SKIP]


def one(a):
    v, seed, o = a; tag = f'{v}{seed}'
    irq, dbg = 'irq' in o, 'dbg' in o
    g = gen.Gen(seed, o['on'].split(',') if 'on' in o else None, irq or dbg)
    for k in o.get('off', '').split(','): g.w.pop(k, None)
    u = g.program(int(o.get('n', 40))); r = random.Random(seed + 1)
    args = [f'+gnt={r.choice([100, 100, 70, 30])}', f'+lat={r.choice([1, 1, 2, 5])}', f'+elw={r.choice([0, 5, 30])}', f'+verilator+seed+{seed + 1}']
    if irq: args.append(f'+irq={r.choice([600, 1500, 4000])}')
    if dbg: args.append(f'+dbg={r.choice([1000, 3000] if gen.STEP else [30, 100, 300])}')

    def run(u, tag):
        try: m = gen.image(u, seed, irq or dbg)
        except AssertionError: return None
        s = model(m)
        if s is None: return None
        x, _ = rtl(v, m, args + [f'+timeout={s.n * 60 + 20000}'], tag)
        return diff(s, x)
    d = run(u, tag)
    if not d: return seed, d, None, None
    # Shrink: drop units, then operations inside the loops
    ch = True
    while ch and 'noshrink' not in o:
        ch = False
        for k in (8, 4, 2, 1):
            i = 1   # the first unit sets the pointers
            while i < len(u):
                w = u[:i] + u[i+k:]
                if len(w) < len(u) and run(w, tag): u = w; ch = True
                else: i += k
        for i, x in enumerate(u):
            for j, l in enumerate(x):
                if isinstance(l, list) and l and isinstance(l[0], list):
                    q = 0
                    while q < len(l):
                        n = l[:q] + l[q+1:]; w = u[:i] + [x[:j] + (n,) + x[j+1:]] + u[i+1:]
                        if run(w, tag): u = w; x = w[i]; l = n; ch = True
                        else: q += 1
    return seed, run(u, tag), u, args


if __name__ == '__main__':
    os.makedirs(T, exist_ok=True)
    v, s0, n = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]); o = dict(x.split('=', 1) for x in sys.argv[4:])
    bad = 0; mx = int(o.get('max', 8))
    with Pool(int(os.environ.get('SLURM_CPUS_PER_TASK', 1))) as p:
        for seed, d, u, a in p.imap_unordered(one, [(v, s, o) for s in range(s0, s0 + n)]):
            if d:
                bad += 1
                print('seed', seed, d[:4], ' '.join(a), flush=True)
                for x in u: print('   ', ' '.join(('[' + ' '.join('/'.join('%08x' % w for w in z) for z in y) + ']') if isinstance(y, list) and y and isinstance(y[0], list) else ' '.join('%08x' % w for w in y) if isinstance(y, list) else str(y) for y in x), flush=True)
                if bad >= mx: p.terminate(); break
    print(f'{v}: {bad} of {n} programs fail', 'classes', o.get('on', 'all'))
    sys.exit(bad != 0)
