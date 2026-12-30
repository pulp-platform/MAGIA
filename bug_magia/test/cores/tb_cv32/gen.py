# Author: Luca Balboni, Fondazione Chips-IT
"""Random programs for cv32e40px. A program is a list of units, each one can be removed when shrinking."""
import random
from iss import M
STEP = 'STEP' in __import__('os').environ
ANY = 'ANY' in __import__('os').environ    # wait, exception and mstatus write also as the last instruction of a loop
G = [5, 6, 7, 8, 9, 15, 28, 31]     # general
P = [10, 11, 12]                    # pointers
OFF = 13                            # small offset
CLASSES = ('alu', 'mul', 'div', 'mem', 'pinc', 'rr', 'mis', 'amo', 'fp', 'fph', 'fdiv', 'csr', 'cv', 'simd', 'cvmac', 'c', 'br', 'jalr', 'exc', 'elw', 'fence', 'mst')


def I(op, d, f3, s, i): return (i & 0xfff) << 20 | s << 15 | f3 << 12 | d << 7 | op
def R(op, d, f3, a, b, f7): return f7 << 25 | b << 20 | a << 15 | f3 << 12 | d << 7 | op
def ST(op, f3, a, b, i): return (i >> 5 & 127) << 25 | b << 20 | a << 15 | f3 << 12 | (i & 31) << 7 | op
def li(d, v):
    v &= M; hi = (v + 0x800) >> 12 & 0xfffff
    return [hi << 12 | d << 7 | 0x37, I(0x13, d, 0, d, v)]
def J(d, i): return (i >> 20 & 1) << 31 | (i >> 1 & 0x3ff) << 21 | (i >> 11 & 1) << 20 | (i >> 12 & 255) << 12 | d << 7 | 0x6f
def B(f3, a, b, i, op=0x63): return (i >> 12 & 1) << 31 | (i >> 5 & 63) << 25 | b << 20 | a << 15 | f3 << 12 | (i >> 1 & 15) << 8 | (i >> 11 & 1) << 7 | op


FPV = [0, 0x80000000, 0x3f800000, 0xbf800000, 0x7f800000, 0xff800000, 0x7fc00000, 0x7f800001, 1, 0x7f7fffff, 0x00800000, 0x007fffff, 0x33800000,
       0x3c00, 0xbc00, 0x7c00, 0x7e00, 0x7c01, 0x0001, 0x7bff, 0x0400, 0x40490fdb, 0x4b800000, 0x4f000000, 0xcf000000]


class Gen:
    def __init__(s, seed, on=None, irq=False):
        s.r = random.Random(seed); s.irq = irq
        c = on or [k for k in CLASSES if s.r.random() < .6] or ['alu']
        s.w = {k: s.r.choice([1, 2, 5]) for k in c}
        if 'exc' in s.w: s.w['exc'] = .5
        if 'fence' in s.w: s.w['fence'] = .3
        s.w.setdefault('alu', 1)

    def g(s): return s.r.choice(G + [0]) if s.r.random() < .97 else s.r.choice(P)
    def d(s): return s.r.choice(G + G + [0])
    def rm(s): return s.r.choice([7, 7, 0, 1, 2, 3, 4])

    def off(s, sz):
        o = s.r.randrange(-64, 64)
        return o if 'mis' in s.w and s.r.random() < .5 else o & -sz

    def one(s, loop=False, last=False):
        """one operation: list of 32 bit words, compressed ones do not end with 11"""
        r = s.r
        while 1:
            k = r.choices(list(s.w), list(s.w.values()))[0]
            if loop and k in ('c', 'br', 'jalr', 'fence') + (() if ANY else ('mst',)) or not ANY and last and k in ('exc', 'elw'): continue
            if k == 'mis': continue
            break
        g, d = s.g, s.d
        if k == 'alu':
            if r.random() < .4: return [I(0x13, d(), r.choice([0, 2, 3, 4, 6, 7]), g(), r.randrange(4096))]
            if r.random() < .2: return [I(0x13, d(), r.choice([1, 5]), g(), r.randrange(32))]
            if r.random() < .1: return [r.randrange(1 << 20) << 12 | d() << 7 | r.choice([0x37, 0x17])]
            f = r.randrange(8); return [R(0x33, d(), f, g(), g(), 32 if f in (0, 5) and r.random() < .5 else 0)]
        if k == 'mul': return [R(0x33, d(), r.randrange(4), g(), g(), 1)]
        if k == 'div': return [R(0x33, d(), r.randrange(4, 8), g(), g(), 1)]
        if k == 'mem':
            f = r.choice([0, 1, 2, 2, 4, 5]); p = r.choice(P); o = s.off(1 << (f & 3))
            if r.random() < .55: return [I(3, d(), f, p, o)]
            return [ST(0x23, f & 3, p, g(), o)]
        if k == 'pinc':
            f = r.choice([0, 1, 2, 2, 4, 5]); p = r.choice(P); o = s.off(1 << (f & 3)) // 4 & -(1 if 'mis' in s.w else 1 << (f & 3))
            if r.random() < .15: return [I(0x13, 16, 0, p, 0), I(0x0b, 16, f, 16, o), R(0x33, d(), 0, 16, g(), 0)]
            if r.random() < .15: return [I(0x13, 16, 0, p, 0), ST(0x2b, f & 3, 16, 16, o), R(0x33, d(), 0, 16, g(), 0)]
            if r.random() < .55: return [I(0x0b, d(), f, p, o)]
            return [ST(0x2b, f & 3, p, g(), o)]
        if k == 'rr':
            p = r.choice(P); sz = r.randrange(3); x = r.choice([0, 4])
            if r.random() < .55: return [R(0x2b, d(), 3, p, OFF, x | sz | (8 if sz < 2 and r.random() < .5 else 0))]
            return [R(0x2b, OFF, 3, p, g(), 16 | x | sz)]
        if k == 'amo':
            p = r.choice(P); q = [I(0x13, 16, 7, p, -4)]
            if r.random() < .3:
                m = [R(0x33, d(), 0, g(), g(), 0)] if r.random() < .5 else []
                return q + [R(0x2f, d(), 2, 16, 0, 2 << 2)] + m + [R(0x2f, d(), 2, 16, g(), 3 << 2)]
            return q + [R(0x2f, d(), 2, 16, g(), r.choice([1, 0, 4, 12, 8, 16, 20, 24, 28]) << 2 | r.randrange(4)) for _ in range(r.choice([1, 1, 2]))]
        if k in ('fp', 'fph'):
            f = 0 if k == 'fp' else 2; x = r.random()
            if x < .3: return [r.choice(G) << 27 | R(r.choice([0x43, 0x47, 0x4b, 0x4f]), d(), s.rm(), g(), g(), f)]
            if x < .6: return [R(0x53, d(), s.rm(), g(), g(), r.choice([0, 1, 2]) << 2 | f)]
            c = r.randrange(6)
            if c == 0: return [R(0x53, d(), r.randrange(3), g(), g(), 4 << 2 | f)]
            if c == 1: return [R(0x53, d(), r.randrange(2), g(), g(), 5 << 2 | f)]
            if c == 2: return [R(0x53, d(), r.randrange(3), g(), g(), 20 << 2 | f)]
            if c == 3: return [R(0x53, d(), 1, g(), 0, 28 << 2 | f)]
            if c == 4: return [R(0x53, d(), s.rm(), g(), r.randrange(2), r.choice([24, 26]) << 2 | f)]
            return [R(0x53, d(), s.rm(), g(), 2 if f == 0 else 0, 8 << 2 | f)]
        if k == 'fdiv':
            f = r.choice([0, 0, 2]);   # normal operands and result
            q = [w for x in (16, 20) for w in [I(0x13, x, 1, g(), 1), I(0x13, x, 5, x, 3)] + ([I(0x13, x, 1, x, 18), I(0x13, x, 5, x, 19)] if f else []) +
                 [I(0x13, 17, 0, 0, 1), I(0x13, 17, 1, 17, 13 if f else 29), R(0x33, x, 6, x, 17, 0)]]
            if r.random() < .3: return q + [R(0x53, d(), 1, 16, 0, 11 << 2 | f), I(0x73, 0, 6, 1, 1)]   # RTZ and NX set: the divider rounds wrong and loses NX
            return q + [R(0x53, d(), 1, 16, 20, 3 << 2 | f), I(0x73, 0, 6, 1, 1)]
        if k == 'csr':
            c = r.choice([1, 1, 1, 3, 0x340] + ([0xCC0, 0xCC2, 0xCC5, 0xCC6] if not loop else []) + ([] if s.irq else [0xB02, 0xC02]) + [2])
            if c >= 0xB02: return [I(0x73, d(), 2, 0, c)]
            if c in (2, 3) and r.random() < .9:
                return [I(0x73, d(), 5, r.randrange(5) if c == 2 else r.randrange(32), c)] if r.random() < .5 else [I(0x73, d(), 2, 0, c)]
            if c in (2, 3): return [I(0x73, d(), 6, 0, c)]
            return [I(0x73, d(), r.choice([1, 2, 3, 5, 6, 7]), g(), c)] if r.random() < .6 else [I(0x73, d(), 2, 0, c)]
        if k == 'cv':
            if r.random() < .5:
                f7 = r.choice([24, 25, 26, 28, 29, 32, 33, 34, 35, 36] + list(range(40, 47)) + [48, 49, 50, 51, 56, 57, 58, 59] + list(range(64, 72)))
                return [R(0x2b, d(), 3, g(), 0 if f7 in (33, 34, 35, 36, 40, 48, 49, 50, 51) else r.randrange(32) if f7 in (56, 57) else g(), f7)]
            f3 = r.randrange(4); f2 = r.randrange(4)
            if f3 == 0 and f2 == 3 or f3 == 1 and f2 == 2: f2 = 0
            i3 = r.randrange(32)
            if f3 == 1 and f2 == 3: i3 &= 3
            i2 = r.randrange(32)
            if f3 == 0 and f2 == 2 and i3 + i2 > 31: i2 = 31 - i3
            return [R(0x5b, d(), f3, g(), i2 if f3 < 2 else g(), f2 << 5 | i3)]
        if k == 'cvmac':
            if r.random() < .3: return [R(0x2b, d(), 3, g(), g(), r.choice([72, 73]))]
            return [R(0x5b, d(), r.randrange(4, 8), g(), g(), r.randrange(128))]
        if k == 'simd': return [s.simd()]
        if k == 'c':
            a, b, c3 = r.choice(G), r.choice(G), r.choice([0, 1, 7])
            x = r.randrange(9); im = r.randrange(1, 32)
            if x == 0: return [0x8002 | 1 << 12 | a << 7 | b << 2]       # c.add
            if x == 1: return [0x8002 | a << 7 | b << 2]                 # c.mv
            if x == 2: return [0x4001 | a << 7 | im << 2]                # c.li
            if x == 3: return [0x0001 | a << 7 | im << 2]                # c.addi
            if x == 4: return [0x0002 | a << 7 | im << 2]                # c.slli
            if x == 5: return [0x8C01 | c3 << 7 | r.randrange(4) << 5 | r.choice([0, 1, 7]) << 2]
            if x == 6: return [0x4000 | r.choice([2, 3, 4]) << 7 | c3 << 2 | r.randrange(8) << 10]   # c.lw
            if x == 7: return [0xC000 | r.choice([2, 3, 4]) << 7 | c3 << 2 | r.randrange(8) << 10]   # c.sw
            return [0x8001 | r.randrange(3) << 10 | c3 << 7 | im << 2]
        if k == 'br':
            n = r.randrange(1, 4); body = [w for _ in range(n) for w in s.plain()]; l = 4 + size(body)
            x = r.random()
            if x < .5: q = B(r.choice([0, 1, 4, 5, 6, 7]), g(), g(), l)
            elif x < .8: q = B(r.choice([6, 7]), g(), r.randrange(32), l, 0x0b)
            else: q = J(d(), l)
            return [q] + body
        if k == 'jalr':
            n = r.randrange(1, 4); body = [w for _ in range(n) for w in s.plain()]
            t = r.choice([[], [I(3, 17, 2, 0, 0x440)], [R(0x33, 17, 0, 17, 18, 1)], [R(0x33, 17, 5, 17, 18, 1)], [R(0x53, 17, 0, 17, 17, 16)], [R(0x53, 17, 0, 17, 0, 0)],
                          [R(0x53, 17, 7, 17, 19, 3 << 2)], [R(0x33, 17, 3, 17, 20, 1)], [R(0x5b, 17, 3, 17, 0, 0)]])
            z = s.plain(1) if r.random() < .5 else []
            mid = [0x00000597 & ~0xf80 | 17 << 7]                       # auipc x17
            pre = li(18, 1) + li(19, 0x3f800000) + [ST(0x23, 2, 0, 17, 0x440)] + t + z
            n4 = 4 + 4 + size(pre) + 4 + size(body)
            if t and t[0] == R(0x33, 17, 3, 17, 20, 1): pre = [I(0x13, 20, 0, 0, 1), I(0x13, 17, 5, 17, 0)] + z; n4 = 8 + size(pre) + 4 + size(body)
            return mid + [I(0x13, 17, 0, 17, n4)] + pre + [I(0x67, d(), 0, 17, 0)] + body
        if k == 'exc':
            return [r.choice([0x73, 0x00100073, 0xffffffff, 0x0000707f] + ([] if loop else [0x9002, 0x8002, 0x0000]))]
        if k == 'elw': return [0x20 << 12 | 16 << 7 | 0x37, I(0x0b, d(), 3, 16, 0x10)]
        if k == 'fence': return [r.choice([0x0ff0000f, 0x0000100f, 0x10500073])]
        if k == 'mst': return [I(0x73, 0, r.choice([6, 7]), 8, 0x300)]
        raise KeyError(k)

    def plain(s, short=False):
        while 1:
            w = s.one(True)
            if not short or len(w) == 1: return w

    def simd(s):
        r = s.r; g, d = s.g, s.d
        while 1:
            f5 = r.randrange(32); F = r.random() < .35; by = r.randrange(2); mode = r.choice([0, 2, 3]); r2 = g(); b25 = 0
            if mode == 3: r2 = r.randrange(32); b25 = r.randrange(2)
            if not F:
                if f5 <= 13 or 16 <= f5 <= 21:
                    if f5 in (8, 9, 10) and mode == 3: r2 &= 3 if by else 7
                    f3 = mode << 1 | by
                elif f5 == 14: f3 = by; r2 = b25 = 0
                elif f5 == 23: f3 = r.randrange(6); r2 = r.randrange(2) if f3 & 1 else 0; b25 = r.randrange(2)
                elif f5 == 24:
                    f3 = r.choice([0, 1, 6, 7]); r2 = [g(), r.randrange(2), r.randrange(32)][max(0, f3 - 5)]; b25 = r.randrange(2) if f3 > 1 else 0
                elif f5 in (25, 26, 27): f3 = 7; r2 = r.randrange(32); b25 = r.randrange(2)
                elif f5 == 28: f3 = by; r2 = g(); b25 = 0
                elif f5 == 30: f3 = 0; r2 = g(); b25 = r.randrange(2)
                elif f5 == 31: f3 = 1; r2 = g(); b25 = r.randrange(2)
                else: continue
            else:
                if f5 <= 9: f3 = mode << 1 | by
                elif f5 == 10: f3 = r.randrange(4) << 1; r2 = g(); b25 = r.randrange(2)
                elif f5 == 11: f3 = r2 = b25 = 0
                elif f5 == 12: f3 = r.randrange(4) << 1; r2 = g(); b25 = 0
                elif f5 in (13, 14): f3 = r.randrange(1, 4) << 1; r2 = g(); b25 = 0
                else: continue
            return f5 << 27 | F << 26 | b25 << 25 | r2 << 20 | g() << 15 | f3 << 12 | d() << 7 | 0x7b

    # ---------------------------------------------------------------- units
    def setup(s):
        r = s.r; w = []
        for p in P: w += li(p, 0x18000 + (r.randrange(-1024, 1024) & (-1 if 'mis' in s.w else -4)))
        w += li(OFF, r.randrange(-16, 17) * (1 if 'mis' in s.w else 4))
        for x in r.sample(G, 3): w += li(x, r.choice(FPV) if r.random() < .6 else r.getrandbits(32))
        return ('raw', w)

    def unit(s):
        r = s.r; x = r.random()
        if x < .12: return s.setup()
        if x < .3: return ('loop', r.choice(['setupi', 'setup', 'long']), r.choice([0, 1]), r.choice([0, 1, 2, 3, 5] if ANY else [1, 2, 3, 5]), [s.one(True, False) for _ in range(r.randrange(2, 8))] + [s.one(True, True)])
        if x < .36:
            return ('nest', r.choice(['setupi', 'setup', 'long']), r.choice([1, 2, 3]), r.choice([1, 2, 3]), [s.one(True) for _ in range(r.randrange(0, 3))],
                    [s.one(True) for _ in range(r.randrange(2, 5))] + [s.one(True, True)], [s.one(True) for _ in range(r.randrange(1, 3))] + [s.one(True, True)])
        if x < .4: return ('sw', r.randrange(2, 5), [s.one() for _ in range(r.randrange(2, 6))])
        return ('raw', s.one())

    def program(s, n): return [s.setup()] + [s.unit() for _ in range(n)]


def size(ws): return sum(2 if w & 3 != 3 else 4 for w in ws)


class Asm:
    def __init__(s): s.b = {}
    def put(s, a, ws):
        for w in ws:
            for i in range(2 if w & 3 != 3 else 4): s.b[a + i] = w >> 8*i & 255
            a += 2 if w & 3 != 3 else 4
        return a


def flat(l): return [w for u in l for w in u]


def emit(units, a, asm):
    for u in units:
        if u[0] == 'raw': a = asm.put(a, u[1]); continue
        if u[0] == 'sw':
            b = flat(u[2]); a = asm.put(a, [I(0x13, 14, 0, 0, u[1])]); t = a
            a = asm.put(a, b + [I(0x13, 14, 0, 14, -1)]); a = asm.put(a, [B(1, 14, 0, t - a)]); continue
        if a & 2: a = asm.put(a, [1])

        def loop(a, kind, L, n, body):
            z = len(body)
            while z < 3: body = body + [0x13]; z += 1
            if kind == 'setupi' and z < 31: return asm.put(a, [n << 20 | (z + 1) << 15 | 4 << 12 | (12 | L) << 7 | 0x2b] + body)
            pre = [I(0x13, 14 if L == 0 else 21, 0, 0, n)]; c = 14 if L == 0 else 21
            if kind != 'long': return asm.put(a, pre + [(z + 1) << 20 | c << 15 | 4 << 12 | (14 | L) << 7 | 0x2b] + body)
            return asm.put(a, pre + [3 << 20 | 4 << 12 | L << 7 | 0x2b, (2 + z) << 20 | 4 << 12 | (4 | L) << 7 | 0x2b, c << 15 | 4 << 12 | (10 | L) << 7 | 0x2b] + body)
        if u[0] == 'loop': a = loop(a, u[1], u[2], u[3], flat(u[4]))
        else:
            _, kind, n1, n0, pre, inner, post = u
            t = Asm(); body = flat(pre)
            asm2 = asm; asm = t; e = loop(0, kind, 0, n0, flat(inner)); asm = asm2
            body += [int.from_bytes(bytes(t.b[i + j] for j in range(4)), 'little') for i in range(0, e, 4)] + flat(post)
            body += [0x13] * (2 - len(flat(post)))
            a = loop(a, 'setupi' if len(body) < 30 and kind == 'setupi' else 'setup', 1, n1, body)
    return a


def image(units, seed, irq=False):
    r = random.Random(seed); asm = Asm()
    for i in range(32): asm.put(4*i, [J(0, (0x600 if i == 0 else 0x500) - 4*i)])
    sw = lambda x, a: ST(0x23, 2, 0, x, a)
    lw = lambda x, a: I(3, x, 2, 0, a)
    body = []
    if r.random() < .5:   # interrupt handler that uses the FPU, the multiplier and misaligned accesses
        body = [sw(7, 0x408), sw(8, 0x40C), I(0x73, 7, 2, 0, 3), sw(7, 0x410)] + li(8, 0x40490fdb) + \
               r.sample([R(0x53, 7, 0, 8, 8, 12), R(0x53, 7, 0, 8, 8, 0), R(0x33, 7, 1, 8, 8, 1), R(0x33, 7, 4, 8, 8, 1), I(3, 7, 2, 0, 0x40D), I(0x73, 7, 5, 0, 3)], 3) + \
               [lw(7, 0x410), I(0x73, 0, 1, 7, 3), lw(7, 0x408), lw(8, 0x40C)]
    h = [sw(5, 0x400), sw(6, 0x404), I(0x73, 5, 2, 0, 0x342), I(0x13, 6, 0, 0, 1), R(0x33, 6, 1, 6, 5, 0), 0x20 << 12 | 5 << 7 | 0x37, sw(6, 0) | 5 << 15]
    a = asm.put(0x500, h + body + [lw(6, 0x404), lw(5, 0x400), 0x30200073]); assert a < 0x600
    # Exceptions: log mepc and mcause, skip the instruction
    a = asm.put(0x600, [sw(5, 0x420), sw(6, 0x424), sw(7, 0x428), lw(5, 0x444), I(0x73, 6, 2, 0, 0x341), ST(0x23, 2, 5, 6, 0), I(0x73, 7, 2, 0, 0x342), ST(0x23, 2, 5, 7, 4),
                        I(0x13, 5, 0, 5, 8), I(0x13, 5, 7, 5, 0x7ff), I(0x13, 7, 0, 0, 1), I(0x13, 7, 1, 7, 15), R(0x33, 5, 6, 5, 7, 0), sw(5, 0x444),
                        I(3, 7, 5, 6, 0), I(0x13, 7, 7, 7, 3), I(0x13, 7, 0, 7, -3), I(0x13, 7, 3, 7, 1), I(0x13, 7, 1, 7, 1), I(0x13, 6, 0, 6, 2), R(0x33, 6, 0, 6, 7, 0),
                        I(0x73, 0, 1, 6, 0x341), lw(7, 0x428), lw(6, 0x424), lw(5, 0x420), 0x30200073]); assert a < 0x700
    # Debug program: a halt request is followed by some single steps
    n = random.Random(seed + 7).choice([1, 3, 10, 40]) if STEP else 0
    asm.put(0x700, [I(0x73, 0, 1, 5, 0x7b2), I(0x73, 0, 1, 6, 0x7b3), I(0x73, 5, 2, 0, 0x7b1), sw(5, 0x430), I(0x73, 5, 2, 0, 0x7b0), sw(5, 0x434),
                    I(0x13, 6, 5, 5, 6), I(0x13, 6, 7, 6, 7), I(0x13, 6, 0, 6, -3), B(1, 6, 0, 12), I(0x13, 6, 0, 0, n), sw(6, 0x438),
                    lw(6, 0x438), B(0, 6, 0, 20), I(0x13, 6, 0, 6, -1), sw(6, 0x438), I(0x13, 5, 6, 5, 4), J(0, 8), I(0x13, 5, 7, 5, -5),
                    I(0x73, 0, 1, 5, 0x7b0), 0x20 << 12 | 5 << 7 | 0x37, sw(5, 4) | 5 << 15, I(0x73, 5, 2, 0, 0x7b2), I(0x73, 6, 2, 0, 0x7b3), 0x7b200073])
    asm.put(0x7F0, [J(0, 0)])
    asm.put(0x444, li(0, 0)); asm.put(0x444, [0x13])
    for i, b in enumerate((0x8000).to_bytes(4, 'little')): asm.b[0x444 + i] = b
    a = asm.put(0x1000, li(5, 0xffff0888) + [I(0x73, 0, 1, 5, 0x304), I(0x73, 0, 5, 0, 0x320)] + ([I(0x73, 0, 6, 8, 0x300)] if irq else []))
    for x in range(1, 32): a = asm.put(a, li(x, r.choice(FPV) if r.random() < .3 else r.getrandbits(32)))
    a = asm.put(a, li(17, 0x1000))
    a = emit(units, a, asm)
    if a & 2: a = asm.put(a, [1])
    a = asm.put(a, [sw(1, 0x448), 9 << 12 | 1 << 7 | 0x37, ST(0x23, 2, 1, 2, -248)] + [ST(0x23, 2, 1, x, -256 + 4*x) for x in range(3, 32)] + [lw(2, 0x448), ST(0x23, 2, 1, 2, -252)])
    for i, c in enumerate([3, 0x340, 0xCC2, 0xCC6] + ([] if irq else [0x300, 0xB02])): a = asm.put(a, [I(0x73, 5, 2, 0, c), ST(0x23, 2, 1, 5, -512 + 4*i)])
    a = asm.put(a, [0x20 << 12 | 5 << 7 | 0x37, ST(0x23, 2, 5, 0, 8), J(0, 0), 0x13, 0x13, 0x13, 0x13])
    assert a < 0x8000, 'program too long'
    m = [0] * 32768
    for k, v in asm.b.items(): m[k >> 2] |= v << 8*(k & 3)
    for i in range(0x17000 >> 2, 0x19000 >> 2): m[i] = r.choice(FPV) if r.random() < .3 else r.getrandbits(32)
    return m
