# Author: Luca Balboni, Fondazione Chips-IT
"""Exact FP16/FP32 arithmetic with RISC-V rounding and flags, on Python integers."""
from math import isqrt
NX, UF, OF, DZ, NV = 1, 2, 4, 8, 16
QUIRK = True    # follow the known deviations of fpnew, so that the fuzz looks only at the core
FMT = {'h': (5, 10), 's': (8, 23)}


class F:
    def __init__(s, k):
        s.e, s.m = FMT[k]
        s.w = 1 + s.e + s.m
        s.bias = (1 << (s.e - 1)) - 1
        s.emax = (1 << s.e) - 1
        s.qnan = (s.emax << s.m) | (1 << (s.m - 1))
        s.inf = s.emax << s.m
        s.sb = 1 << (s.w - 1)

    def cls(s, x):
        x &= (1 << s.w) - 1
        e, m, sg = (x >> s.m) & s.emax, x & ((1 << s.m) - 1), x >> (s.w - 1)
        if e == s.emax:
            if m == 0: return sg, 'inf', 0, 0
            return sg, ('qnan' if m >> (s.m - 1) else 'snan'), 0, 0
        if e == 0:
            return sg, ('zero' if m == 0 else 'num'), m, 1 - s.bias - s.m
        return sg, 'num', m | (1 << s.m), e - s.bias - s.m

    def issub(s, x): return ((x >> s.m) & s.emax) == 0

    def rnd(s, sg, m, e, rm, sticky=0):
        """round m*2^e (plus a sticky tail) to the format"""
        if m == 0 and not sticky: return (s.sb if sg else 0), 0
        m = (m << 2) | (1 if sticky else 0); e -= 2
        n = m.bit_length()

        def cut(q):  # integer multiple of 2^q nearest to m*2^e
            sh = q - e
            if sh <= 0: return m << -sh, 0
            r = m >> sh; rest = m & ((1 << sh) - 1)
            if rest:
                half = 1 << (sh - 1)
                up = {0: rest > half or (rest == half and r & 1), 1: 0, 2: sg, 3: not sg, 4: rest >= half}[rm]
                r += 1 if up else 0
            return r, 1 if rest else 0
        top = e + n - 1
        emin = 1 - s.bias
        q = max(top, emin) - s.m
        r, nx = cut(q)
        tiny = False
        if top < emin:  # tininess after rounding with unbounded exponent
            r2, _ = cut(top - s.m)
            t2 = top + (1 if r2.bit_length() > s.m + 1 else 0)
            tiny = t2 < emin
        if r.bit_length() > s.m + 1: r >>= 1; q += 1
        fl = NX if nx else 0
        if QUIRK and r.bit_length() > s.m: tiny = False   # fpnew: no UF when the rounded result is the smallest normal number
        if tiny and nx: fl |= UF
        if r.bit_length() <= s.m: be = 0
        else: be = q + s.m + s.bias
        if be >= s.emax:
            fl = OF | NX
            big = {0: 1, 1: 0, 2: sg, 3: not sg, 4: 1}[rm]
            v = s.inf if big else s.inf - 1
        else: v = (be << s.m) | (r & ((1 << s.m) - 1))
        return v | (s.sb if sg else 0), fl

    def nan(s, *c): return s.qnan, (NV if any(x[1] == 'snan' for x in c) else 0)

    def add(s, a, b, rm): return s.fma(None, a, b, rm)

    def fma(s, a, b, c, rm, np=0, nc=0):
        """a*b+c, a=None means b+c"""
        if a is None: A = (0, 'num', 1, 0)
        else: A = s.cls(a)
        B, C = s.cls(b), s.cls(c)
        sp = A[0] ^ B[0] ^ np; sc = C[0] ^ nc
        k = (A[1], B[1])
        if 'inf' in k and 'zero' in k: return s.qnan, NV
        if any('nan' in x[1] for x in (A, B, C)): return s.nan(A, B, C)
        if 'inf' in k:
            if C[1] == 'inf' and sc != sp: return s.qnan, NV
            return s.inf | (s.sb if sp else 0), 0
        if C[1] == 'inf': return s.inf | (s.sb if sc else 0), 0
        pm, pe = A[2] * B[2], A[3] + B[3]
        e = min(pe, C[3])
        v = (-1 if sp else 1) * (pm << (pe - e)) + (-1 if sc else 1) * (C[2] << (C[3] - e))
        if v == 0:
            sg = sp if (pm == 0 and C[2] == 0 and sp == sc) else (1 if rm == 2 else 0)
            if pm == 0 and C[2] == 0 and sp != sc: sg = 1 if rm == 2 else 0
            return (s.sb if sg else 0), 0
        return s.rnd(1 if v < 0 else 0, abs(v), e, rm)

    def mul(s, a, b, rm):
        A, B = s.cls(a), s.cls(b); sg = A[0] ^ B[0]; k = (A[1], B[1])
        if 'inf' in k and 'zero' in k: return s.qnan, NV
        if any('nan' in x for x in k): return s.nan(A, B)
        if 'inf' in k: return s.inf | (s.sb if sg else 0), 0
        return s.rnd(sg, A[2] * B[2], A[3] + B[3], rm)

    def div(s, a, b, rm):
        A, B = s.cls(a), s.cls(b); sg = A[0] ^ B[0]; S = s.sb if sg else 0
        if any('nan' in x[1] for x in (A, B)): return s.nan(A, B)
        if A[1] == B[1] and A[1] in ('inf', 'zero'): return s.qnan, NV
        if A[1] == 'inf': return s.inf | S, 0
        if B[1] == 'inf' or A[1] == 'zero': return S, 0
        if B[1] == 'zero': return s.inf | S, DZ
        q, r = divmod(A[2] << 64, B[2])
        v, fl = s.rnd(sg, q, A[3] - B[3] - 64, rm, r != 0)
        return v, fl | (UF if s.issub(v) else 0)   # fpnew also flags an exact subnormal quotient

    def sqrt(s, a, rm):
        A = s.cls(a)
        if 'nan' in A[1]: return s.nan(A)
        if A[1] == 'zero': return a & ((1 << s.w) - 1), 0
        if A[0]: return s.qnan, NV
        if A[1] == 'inf': return s.inf, 0
        m, e = A[2], A[3]
        if e & 1: m <<= 1; e -= 1
        m <<= 64; r = isqrt(m)
        return s.rnd(0, r, e // 2 - 32, rm, r * r != m)

    def lt(s, a, b, eq):
        """ordered compare a<b or a<=b on non NaN values"""
        def key(x):
            x &= (1 << s.w) - 1
            return -(x & (s.sb - 1)) if x & s.sb else x
        return key(a) <= key(b) if eq else key(a) < key(b)

    def cmp(s, op, a, b):
        A, B = s.cls(a), s.cls(b); k = (A[1], B[1])
        if any('nan' in x for x in k):
            return 0, (NV if op != 'eq' or 'snan' in k else 0)
        if op == 'eq': return int(s.lt(a, b, 1) and s.lt(b, a, 1)), 0
        return int(s.lt(a, b, op == 'le')), 0

    def minmax(s, a, b, mx):
        A, B = s.cls(a), s.cls(b); k = (A[1], B[1]); msk = (1 << s.w) - 1
        fl = NV if 'snan' in k else 0
        if 'nan' in A[1] and 'nan' in B[1]: return s.qnan, fl
        if 'nan' in A[1]: return b & msk, fl
        if 'nan' in B[1]: return a & msk, fl
        if A[1] == B[1] == 'zero': return ((s.sb if (A[0] & B[0] if mx else A[0] | B[0]) else 0)), fl
        return (b if (s.lt(a, b, 0) == bool(mx)) else a) & msk, fl

    def classify(s, a):
        A = s.cls(a)
        if A[1] == 'snan': return 1 << 8
        if A[1] == 'qnan': return 1 << 9
        i = {'inf': 0, 'num': 2 if s.issub(a) else 1, 'zero': 3}[A[1]]
        return 1 << (i if A[0] else 7 - i)

    def toint(s, a, rm, uns):
        A = s.cls(a); lo, hi = (0, 2**32 - 1) if uns else (-2**31, 2**31 - 1)
        if 'nan' in A[1]: return hi & 0xffffffff, NV
        if A[1] == 'inf': return (lo if A[0] else hi) & 0xffffffff, NV
        if A[1] == 'zero': return 0, 0
        m, e, sg = A[2], A[3], A[0]
        nx = 0
        if e >= 0: v = m << e
        else:
            v = m >> -e; rest = m & ((1 << -e) - 1); half = 1 << (-e - 1)
            if rest:
                nx = NX
                v += 1 if {0: rest > half or (rest == half and v & 1), 1: 0, 2: sg, 3: not sg, 4: rest >= half}[rm] else 0
        if sg: v = -v
        if QUIRK and v == -2**31: nx = NV
        if v < lo: return lo & 0xffffffff, NV
        if v > hi: return hi & 0xffffffff, NV
        return v & 0xffffffff, nx

    def fromint(s, x, rm, uns):
        v, fl = s.rnd(1, 2**32 - x, 0, rm) if not uns and x >> 31 else s.rnd(0, x, 0, rm)
        return v, (NV | NX if QUIRK and fl & OF else fl)

    def cvt(s, a, src, rm):
        A = src.cls(a)
        if 'nan' in A[1]: return s.nan(A)
        S = s.sb if A[0] else 0
        if A[1] == 'inf':
            if QUIRK: return (s.inf - (0 if {0: 1, 1: 0, 2: A[0], 3: not A[0], 4: 1}[rm] else 1)) | S, NX
            return s.inf | S, 0
        if A[1] == 'zero': return S, 0
        return s.rnd(A[0], A[2], A[3], rm)


H, S = F('h'), F('s')
