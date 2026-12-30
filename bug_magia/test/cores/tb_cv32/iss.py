# Author: Luca Balboni, Fondazione Chips-IT
"""RV32IMAC + Zicsr + Zfinx + Zhinx + CORE-V extensions of cv32e40p v1.8.3, written from the user manual."""
import fp
M = 0xffffffff
MMIO = 0x20000


def sx(v, n): v &= (1 << n) - 1; return v - (1 << n) if v >> (n - 1) else v
def s32(v): return v - (1 << 32) if v & 0x80000000 else v


class Trap(Exception):
    def __init__(s, cause): s.cause = cause


class ISS:
    def __init__(s, words, box=1):
        s.mem = bytearray(0x20000)
        for i, w in enumerate(words): s.mem[4*i:4*i+4] = w.to_bytes(4, 'little')
        s.x = [0]*32; s.pc = 0; s.n = 0; s.done = False; s.box = box
        s.csr = {0x300: 0x1800, 0x304: 0, 0x305: 1, 0x340: 0, 0x341: 0, 0x342: 0, 1: 0, 2: 0}
        s.ls = [0, 0]; s.le = [0, 0]; s.lc = [0, 0]; s.res = None; s.instret = 0; s.inh = 0xD; s.elw = 0
        s.trace = None; s.seen = set()

    def ld(s, a, n):
        a &= M
        if a >= MMIO: s.elw += 1; return 0x5A5A0000
        return int.from_bytes(s.mem[a:a+n], 'little')

    def st(s, a, v, n):
        a &= M
        if a >= MMIO:
            if a == MMIO + 8: s.done = True
            return
        s.mem[a:a+n] = (v & ((1 << 8*n) - 1)).to_bytes(n, 'little')

    # ---------------------------------------------------------------- CSRs
    def rcsr(s, a):
        if a in (1, 2, 0x340, 0x341, 0x342, 0x300, 0x304, 0x305): return s.csr[a]
        if a == 3: return s.csr[1] | s.csr[2] << 5
        if 0xCC0 <= a <= 0xCC6 and a != 0xCC3:
            i = (a >> 2) & 1; return (s.ls, s.le, s.lc)[a & 3][i]
        if a in (0xB02, 0xC02): return s.instret & M
        if a in (0xCD0, 0xF14): return 5
        if a == 0xCD1: return 3
        if a == 0xCD2: return 1
        if a == 0x320: return s.inh
        raise Trap(2)

    def wcsr(s, a, v):
        if a == 1: s.csr[1] = v & 31
        elif a == 2: s.csr[2] = v & 7
        elif a == 3: s.csr[1] = v & 31; s.csr[2] = v >> 5 & 7
        elif a == 0x340: s.csr[a] = v
        elif a == 0x341: s.csr[a] = v & ~1
        elif a == 0x342: s.csr[a] = v & 0x8000001f
        elif a == 0x300: s.csr[a] = 0x1800 | (v & 0x88)
        elif a == 0x304: s.csr[a] = v & 0xffff0888
        elif a == 0x305: s.csr[a] = (v & 0xffffff00) | (v & 1)
        elif a == 0x320: s.inh = v & 0xffffffff
        else: raise Trap(2)

    # ---------------------------------------------------------------- step
    def step(s):
        pc = s.pc; lo = s.ld(pc, 2)
        s.rd = None
        try:
            if lo & 3 != 3: w = expand(lo); ilen = 2
            else: w = s.ld(pc, 4); ilen = 4
            if w is None: raise Trap(2)
            s.npc = pc + ilen; s.ilen = ilen
            inh = s.inh; s.ex(w, pc)
            s.instret += not (inh >> 2 & 1)
            for i in (0, 1):
                if s.lc[i] and s.le[i] == pc + 4 and ilen == 4:
                    s.lc[i] -= 1
                    if s.lc[i]: s.npc = s.ls[i]; break
        except Trap as t:
            s.csr[0x341] = pc; s.csr[0x342] = t.cause
            st = s.csr[0x300]; s.csr[0x300] = 0x1800 | (0x80 if st & 8 else 0)
            s.npc = s.csr[0x305] & ~0xff
        s.x[0] = 0
        if s.trace is not None: s.trace.append((pc, tuple(s.x)))
        s.pc = s.npc; s.n += 1

    def run(s, start, limit):
        s.pc = start
        while not s.done:
            s.step()
            if s.n > limit: return False
        return True

    def ex(s, w, pc):
        x = s.x; op = w & 0x7f; rd = w >> 7 & 31; f3 = w >> 12 & 7; r1 = w >> 15 & 31; r2 = w >> 20 & 31; f7 = w >> 25
        a, b = x[r1], x[r2]; immi = sx(w >> 20, 12); imms = sx((w >> 25) << 5 | rd, 12)
        s.seen.add((op, f3, f7 if op in (0x33, 0x53, 0x2b, 0x7b, 0x2f) else (w >> 30 if op == 0x5b else 0)))
        def W(v): x[rd] = v & M
        if op == 0x37: W(w & 0xfffff000)
        elif op == 0x17: W(pc + (w & 0xfffff000))
        elif op == 0x6f:
            W(pc + s.ilen)
            s.npc = pc + sx((w >> 31) << 20 | (w >> 12 & 0xff) << 12 | (w >> 20 & 1) << 11 | (w >> 21 & 0x3ff) << 1, 21) & M
        elif op == 0x67:
            if f3: raise Trap(2)
            W(pc + s.ilen); s.npc = (a + immi) & ~1 & M
        elif op == 0x63 or (op == 0x0b and f3 >= 6):
            t = sx((w >> 31) << 12 | (w >> 7 & 1) << 11 | (w >> 25 & 0x3f) << 5 | (w >> 8 & 15) << 1, 13)
            if op == 0x0b: c = (a == sx(r2, 5) & M) != (f3 == 7)
            elif f3 in (2, 3): raise Trap(2)
            else: c = [a == b, a != b, 0, 0, s32(a) < s32(b), s32(a) >= s32(b), a < b, a >= b][f3]
            if c: s.npc = (pc + t) & M
        elif op == 0x03:
            if f3 in (3, 6, 7): raise Trap(2)
            W(s.lde(a + immi, f3))
        elif op == 0x23:
            if f3 > 2: raise Trap(2)
            s.st(a + imms, b, 1 << f3)
        elif op == 0x13:
            i = immi & M; sh = r2
            if f3 == 0: W(a + i)
            elif f3 == 1:
                if f7: raise Trap(2)
                W(a << sh)
            elif f3 == 2: W(s32(a) < immi)
            elif f3 == 3: W(a < i)
            elif f3 == 4: W(a ^ i)
            elif f3 == 5:
                if f7 == 0: W(a >> sh)
                elif f7 == 32: W(s32(a) >> sh)
                else: raise Trap(2)
            elif f3 == 6: W(a | i)
            else: W(a & i)
        elif op == 0x33:
            if f7 == 0: W([a + b, a << (b & 31), s32(a) < s32(b), a < b, a ^ b, a >> (b & 31), a | b, a & b][f3])
            elif f7 == 32 and f3 in (0, 5): W(a - b if f3 == 0 else s32(a) >> (b & 31))
            elif f7 == 1:
                A, B = s32(a), s32(b)
                if f3 == 0: W(a * b)
                elif f3 == 1: W(A * B >> 32)
                elif f3 == 2: W(A * b >> 32)
                elif f3 == 3: W(a * b >> 32)
                elif f3 == 4: W(M if b == 0 else (a if A == -2**31 and B == -1 else (abs(A) // abs(B)) * (1 if (A < 0) == (B < 0) else -1)))
                elif f3 == 5: W(M if b == 0 else a // b)
                elif f3 == 6: W(a if b == 0 else (abs(A) % abs(B)) * (-1 if A < 0 else 1))
                else: W(a if b == 0 else a % b)
            else: raise Trap(2)
        elif op == 0x0f:
            if f3 > 1: raise Trap(2)
        elif op == 0x73: s.system(w, pc, rd, f3, r1, a)
        elif op == 0x2f: s.amo(w, rd, f3, a, b)
        elif op in (0x53, 0x43, 0x47, 0x4b, 0x4f): s.float(w, op, rd, f3, a, b)
        elif op == 0x0b:
            if f3 == 3: W(s.ld(a + immi, 4))
            else: x[r1] = (a + immi) & M if r1 else 0; W(s.lde(a, f3))
        elif op == 0x2b: s.cus1(w, pc, rd, f3, r1, r2, a, b, imms)
        elif op == 0x5b: s.cus2(w, rd, f3, a, b, r2)
        elif op == 0x7b: s.simd(w, rd, f3, a, b)
        else: raise Trap(2)

    def lde(s, a, f3):
        n = 1 << (f3 & 3); v = s.ld(a, n)
        return v if f3 & 4 else sx(v, 8*n) & M

    def system(s, w, pc, rd, f3, r1, a):
        if f3 == 0:
            if w == 0x00000073: raise Trap(11)
            if w == 0x00100073: raise Trap(3)
            if w == 0x10500073: return
            if w == 0x30200073:
                st = s.csr[0x300]; s.csr[0x300] = 0x1880 | (8 if st & 0x80 else 0); s.npc = s.csr[0x341]; return
            raise Trap(2)
        if f3 == 4: raise Trap(2)
        c = w >> 20; v = r1 if f3 & 4 else a; wr = (f3 & 3) == 1 or r1 != 0
        if wr and c >> 10 == 3: raise Trap(2)
        o = s.rcsr(c)
        if wr: s.wcsr(c, [0, v, o | v, o & ~v][f3 & 3] & M)
        s.x[rd] = o & M

    def amo(s, w, rd, f3, a, b):
        f = w >> 27
        if f3 != 2: raise Trap(2)
        if f == 2: s.x[rd] = s.ld(a, 4); s.res = a; return
        if f == 3:
            ok = s.res == a; s.res = None
            if ok: s.st(a, b, 4)
            s.x[rd] = 0 if ok else 1; return
        o = s.ld(a, 4); A, B = s32(o), s32(b)
        v = {1: b, 0: o + b, 4: o ^ b, 12: o & b, 8: o | b, 16: min(A, B), 20: max(A, B), 24: min(o, b), 28: max(o, b)}.get(f)
        if v is None: raise Trap(2)
        s.st(a, v, 4); s.x[rd] = o

    def float(s, w, op, rd, f3, a, b):
        fmt = w >> 25 & 3; f5 = w >> 27; r2 = w >> 20 & 31
        if fmt not in (0, 2): raise Trap(2)
        F = fp.S if fmt == 0 else fp.H
        rm = s.csr[2] if f3 == 7 else f3
        def ck():
            if rm > 4: raise Trap(2)
            return rm
        isf = True
        if op != 0x53:
            c = s.x[w >> 27]; ck()
            v, fl = F.fma(a, b, c, rm, op in (0x4b, 0x4f), op in (0x47, 0x4f))
        elif f5 in (0, 1): v, fl = F.fma(None, a, b, ck(), 0, f5)
        elif f5 == 2: v, fl = F.mul(a, b, ck())
        elif f5 == 3: v, fl = F.div(a, b, [0, 1, 3, 2, 1][ck()] if fp.QUIRK else ck())
        elif f5 == 11:
            if r2: raise Trap(2)
            v, fl = F.sqrt(a, [0, 1, 3, 2, 1][ck()] if fp.QUIRK else ck())
        elif f5 == 4:
            if f3 > 2: raise Trap(2)
            sb = F.sb; m = (sb << 1) - 1
            t = [b, ~b, a ^ b][f3] & sb; v, fl = (a & (sb - 1)) | t, 0
        elif f5 == 5:
            if f3 > 1: raise Trap(2)
            v, fl = F.minmax(a, b, f3)
        elif f5 == 20:
            if f3 > 2: raise Trap(2)
            v, fl = F.cmp(['le', 'lt', 'eq'][f3], a, b); isf = False
        elif f5 == 28:
            if f3 != 1 or r2: raise Trap(2)
            v, fl = F.classify(a), 0; isf = False
        elif f5 == 24:
            if r2 > 1: raise Trap(2)
            v, fl = F.toint(a, ck(), r2); isf = False
        elif f5 == 26:
            if r2 > 1: raise Trap(2)
            v, fl = F.fromint(a, ck(), r2)
        elif f5 == 8:
            if (fmt, r2) == (0, 2): v, fl = fp.S.cvt(a, fp.H, ck())
            elif (fmt, r2) == (2, 0): v, fl = fp.H.cvt(a, fp.S, ck())
            else: raise Trap(2)
        else: raise Trap(2)
        if isf and fmt == 2:  # Zhinx: sign extended; fpnew: ones
            v = v & 0xffff | 0xffff0000 if s.box else sx(v, 16) & M
        s.csr[1] |= fl; s.x[rd] = v & M

    # ---------------------------------------------------------------- CORE-V
    def cus1(s, w, pc, rd, f3, r1, r2, a, b, imms):
        x = s.x; f7 = w >> 25
        def W(v): x[rd] = v & M
        if f3 <= 2:
            s.st(a, b, 1 << f3)
            if r1: x[r1] = (a + imms) & M
            return
        if f3 == 4:
            fn = w >> 8 & 15; L = rd & 1; I = w >> 20
            if fn in (0, 2, 4) and r1 or fn in (1, 3, 5) and I or fn > 7: raise Trap(2)
            if fn == 0: s.ls[L] = (pc + 4*I) & M
            elif fn == 1: s.ls[L] = a & ~3
            elif fn == 2: s.le[L] = (pc + 4*I) & M
            elif fn == 3: s.le[L] = a & ~3
            elif fn == 4: s.lc[L] = I
            elif fn == 5: s.lc[L] = a
            else:
                s.ls[L] = pc + 4; s.le[L] = (pc + 4*(r1 if fn == 6 else I)) & M; s.lc[L] = I if fn == 6 else a
            return
        if f3 != 3: raise Trap(2)
        if f7 < 16:
            sz = f7 & 3
            if sz == 3 or f7 in (10, 14): raise Trap(2)
            ad = a + b if f7 & 4 else a
            v = s.lde(ad, sz | (4 if f7 & 8 else 0))
            if not f7 & 4 and r1: x[r1] = (a + b) & M
            W(v); return
        if f7 < 24:
            if f7 & 3 == 3: raise Trap(2)
            c = x[rd]; s.st(a + c if f7 & 4 else a, b, 1 << (f7 & 3))
            if not f7 & 4 and r1: x[r1] = (a + c) & M
            return
        if f7 < 32: 
            k = {24: 0, 25: 1, 26: 2, 28: 4, 29: 5}.get(f7)
            if k is None: raise Trap(2)
            W(bits(k, a, x[rd], b >> 5 & 31, b & 31)); return
        if f7 in (33, 34, 35, 36, 40, 48, 49, 50, 51) and r2: raise Trap(2)
        A, B = s32(a), s32(b)
        if f7 == 32: r = b & 31; W(a >> r | a << (32 - r))
        elif f7 == 33: W(32 if a == 0 else (a & -a).bit_length() - 1)
        elif f7 == 34: W(32 if a == 0 else a.bit_length() - 1)
        elif f7 == 35: W(0 if a == 0 else (31 - (a if A >= 0 else ~a & M).bit_length()))
        elif f7 == 36: W(bin(a).count('1'))
        elif f7 == 40: W(abs(A))
        elif f7 == 41: W(A <= B)
        elif f7 == 42: W(a <= b)
        elif f7 == 43: W(min(A, B))
        elif f7 == 44: W(min(a, b))
        elif f7 == 45: W(max(A, B))
        elif f7 == 46: W(max(a, b))
        elif f7 == 48: W(sx(a, 16))
        elif f7 == 49: W(a & 0xffff)
        elif f7 == 50: W(sx(a, 8))
        elif f7 == 51: W(a & 0xff)
        elif f7 in (56, 57, 58, 59):
            u = ((1 << r2) - 1) >> 1 if f7 < 58 else b & 0x7fffffff
            lo = 0 if f7 & 1 else -(u + 1)
            W(lo if A <= lo else u if A >= u else A)
        elif 64 <= f7 < 72: W(addn(x[rd], a, b & 31, f7 & 1, f7 & 2, f7 & 4))
        elif f7 == 72: W(x[rd] + a * b)
        elif f7 == 73: W(x[rd] - a * b)
        else: raise Trap(2)

    def cus2(s, w, rd, f3, a, b, r2):
        x = s.x; f2 = w >> 30; I3 = w >> 25 & 31
        if f3 < 2:
            k = {(0, 0): 0, (1, 0): 1, (2, 0): 2, (0, 1): 4, (1, 1): 5}.get((f2, f3))
            if k is not None: x[rd] = bits(k, a, x[rd], I3, r2) & M; return
            if (f2, f3) != (3, 1) or I3 > 3: raise Trap(2)
            g = {0: 1, 1: 2, 2: 3, 3: 1}[I3]; v = a << r2 & M; o = 0; n = 32 // g
            for i in range(n): o |= (v >> (32 - g*(i+1)) & ((1 << g) - 1)) << (g*i)
            x[rd] = o
        elif f3 < 4: x[rd] = addn(a, b, I3, f2 & 1, f2 & 2, f3 & 1) & M
        else:
            hi = f2 & 1; A, B = (a >> 16, b >> 16) if hi else (a & 0xffff, b & 0xffff)
            sg = not f3 & 1
            if sg: A, B = sx(A, 16), sx(B, 16)
            v = A * B + (x[rd] if f3 & 2 else 0) + ((1 << I3 >> 1) if f2 & 2 else 0)
            v &= M
            x[rd] = (s32(v) >> I3 if sg else v >> I3) & M

    def simd(s, w, rd, f3, a, b):
        x = s.x; f6 = w >> 26; bit25 = w >> 25 & 1; o = x[rd]; r2 = w >> 20 & 31
        by = f3 & 1; n = 8 if by else 16; N = 32 // n; mk = (1 << n) - 1; mode = f3 >> 1
        i6 = (r2 << 1) | bit25
        el = lambda v, i, sg: sx(v >> n*i, n) if sg else v >> n*i & mk
        def put(l): return sum((v & mk) << n*i for i, v in enumerate(l))
        def op2(i, sg, simm):
            if mode == 3: v = (sx(i6, 6) if simm else i6) & mk; return sx(v, n) if sg else v
            return el(b, 0 if mode == 2 else i, sg)
        F, f5 = f6 & 1, f6 >> 1
        if mode < 3 and bit25 and (F, f5) not in ((1, 10), (0, 23), (0, 30), (0, 31)): raise Trap(2)
        if not F and f5 <= 13:
            if mode == 1: raise Trap(2)
            if f5 in (8, 9, 10) and mode == 3 and r2 >> (2 if by else 3): raise Trap(2)
            r = []
            for i in range(N):
                sg = f5 in (0, 1, 2, 4, 6, 9); A = el(a, i, sg)
                if f5 in (8, 9, 10): B = op2(i, 0, 1) & (n - 1)
                else: B = op2(i, sg, f5 not in (3, 5, 7))
                if f5 == 0: v = A + B
                elif f5 == 1: v = A - B
                elif f5 == 2: v = sx(A + B, n) >> 1
                elif f5 == 3: v = (A + B & mk) >> 1
                elif f5 in (4, 5): v = min(A, B)
                elif f5 in (6, 7): v = max(A, B)
                elif f5 in (8, 9): v = A >> B
                elif f5 == 10: v = A << B
                elif f5 == 11: v = A | B
                elif f5 == 12: v = A ^ B
                else: v = A & B
                r.append(v)
            x[rd] = put(r)
        elif not F and f5 == 14:
            if mode or r2: raise Trap(2)
            x[rd] = put([abs(el(a, i, 1)) for i in range(N)])
        elif not F and 16 <= f5 <= 21:
            if mode == 1: raise Trap(2)
            k = (f5 - 16) % 3; v = o if f5 >= 19 else 0
            for i in range(N): v += el(a, i, k == 2) * op2(i, k > 0, k > 0)
            x[rd] = v & M
        elif not F and f5 == 23:
            if f3 > 5 or (r2 if not by else r2 > 1): raise Trap(2)
            i = i6 & (N - 1) if not by else (r2 & 1) << 1 | bit25
            if f3 >> 1 == 0: x[rd] = el(a, i, 1) & M
            elif f3 >> 1 == 1: x[rd] = el(a, i, 0)
            else: x[rd] = o & ~(mk << n*i) & M | (a & mk) << n*i
        elif not F and f5 == 24:
            if f3 == 0: x[rd] = put([el(a, b >> 16*i & 1, 0) for i in range(2)])
            elif f3 == 1: x[rd] = put([el(a, b >> 8*i & 3, 0) for i in range(4)])
            elif f3 == 6:
                if r2 > 1: raise Trap(2)
                x[rd] = put([el(a, i6 & 1, 0), el(a, i6 >> 1 & 1, 0)])
            elif f3 == 7: x[rd] = put([el(a, i6 & 3, 0), el(a, i6 >> 2 & 3, 0), el(a, i6 >> 4 & 3, 0), el(a, 0, 0)])
            else: raise Trap(2)
        elif not F and f5 in (25, 26, 27):
            if f3 != 7: raise Trap(2)
            x[rd] = put([el(a, i6 & 3, 0), el(a, i6 >> 2 & 3, 0), el(a, i6 >> 4 & 3, 0), el(a, f5 - 24, 0)])
        elif not F and f5 == 28:
            if f3 > 1: raise Trap(2)
            lg = 2 if by else 1
            x[rd] = put([el(a if b >> n*i >> lg & 1 else o, b >> n*i & (N - 1), 0) for i in range(N)])
        elif not F and f5 == 30:
            if f3: raise Trap(2)
            x[rd] = (a >> 16) << 16 | b >> 16 if bit25 else (a & 0xffff) << 16 | b & 0xffff
        elif not F and f5 == 31:
            if f3 != 1: raise Trap(2)
            p = (a & 0xff) << 8 | b & 0xff
            x[rd] = p << 16 | o & 0xffff if bit25 else o & 0xffff0000 | p
        elif F and f5 <= 9:
            if mode == 1: raise Trap(2)
            sg = f5 < 6; r = []
            for i in range(N):
                A = el(a, i, sg); B = op2(i, sg, sg)
                c = [A == B, A != B, A > B, A >= B, A < B, A <= B, A > B, A >= B, A < B, A <= B][f5]
                r.append(mk if c else 0)
            x[rd] = put(r)
        elif F and 10 <= f5 <= 14:
            if by: raise Trap(2)
            d = f3 >> 1; al, ah, bl, bh = sx(a, 16), sx(a >> 16, 16), sx(b, 16), sx(b >> 16, 16)
            if f5 == 10:
                if bit25: x[rd] = o & 0xffff | ((sx(al*bh + ah*bl, 32) >> 15 + d) & 0xffff) << 16
                else: x[rd] = o & 0xffff0000 | (sx(al*bl - ah*bh, 32) >> 15 + d) & 0xffff
            elif f5 == 11:
                if f3 or r2: raise Trap(2)
                x[rd] = (-ah & 0xffff) << 16 | al & 0xffff
            elif f5 == 12: x[rd] = ((sx(bl - al, 16) >> d) & 0xffff) << 16 | (sx(ah - bh, 16) >> d) & 0xffff
            else:
                if not d: raise Trap(2)
                q = 1 if f5 == 13 else -1
                x[rd] = ((sx(ah + q*bh, 16) >> d) & 0xffff) << 16 | (sx(al + q*bl, 16) >> d) & 0xffff
        else: raise Trap(2)


def bits(k, a, d, w, p):
    """k: 0 extract, 1 extractu, 2 insert, 4 clear, 5 set; w+1 bits at position p"""
    top = min(w + p, 31); n = top - p + 1; m = (1 << n) - 1
    if k == 0: return sx(a >> p & m, n)
    if k == 1: return a >> p & m
    if k == 2: return d & ~(m << p) | (a & m) << p
    if k == 4: return a & ~(m << p)
    return a | m << p


def addn(a, b, n, uns, rn, sub):
    v = (a - b if sub else a + b) + ((1 << n >> 1) if rn else 0)
    v &= M
    return v >> n if uns else s32(v) >> n


# -------------------------------------------------------------------- RV32C
def expand(c):
    q = c & 3; f = c >> 13; rd = c >> 7 & 31; r2 = c >> 2 & 31; rp = 8 + (c >> 2 & 7); sp = 8 + (c >> 7 & 7)
    im = sx((c >> 12 & 1) << 5 | r2, 6)
    I = lambda op, d, f3, s1, i: (i & 0xfff) << 20 | s1 << 15 | f3 << 12 | d << 7 | op
    R = lambda op, d, f3, s1, s2, f7: f7 << 25 | s2 << 20 | s1 << 15 | f3 << 12 | d << 7 | op
    ST = lambda f3, s1, s2, i: (i >> 5 & 127) << 25 | s2 << 20 | s1 << 15 | f3 << 12 | (i & 31) << 7 | 0x23
    B = lambda f3, s1, i: (i >> 12 & 1) << 31 | (i >> 5 & 63) << 25 | s1 << 15 | f3 << 12 | (i >> 1 & 15) << 8 | (i >> 11 & 1) << 7 | 0x63
    J = lambda d, i: (i >> 20 & 1) << 31 | (i >> 1 & 0x3ff) << 21 | (i >> 11 & 1) << 20 | (i >> 12 & 255) << 12 | d << 7 | 0x6f
    if q == 0:
        lw = (c >> 10 & 7) << 3 | (c >> 6 & 1) << 2 | (c >> 5 & 1) << 6
        if f == 0:
            i = (c >> 11 & 3) << 4 | (c >> 7 & 15) << 6 | (c >> 6 & 1) << 2 | (c >> 5 & 1) << 3
            return I(0x13, rp, 0, 2, i) if i else None
        if f == 2: return I(3, rp, 2, sp, lw)
        if f == 6: return ST(2, sp, rp, lw)
        return None
    if q == 1:
        if f == 0: return I(0x13, rd, 0, rd, im)
        if f in (1, 5):
            i = sx((c >> 12 & 1) << 11 | (c >> 11 & 1) << 4 | (c >> 9 & 3) << 8 | (c >> 8 & 1) << 10 | (c >> 7 & 1) << 6 | (c >> 6 & 1) << 7 | (c >> 3 & 7) << 1 | (c >> 2 & 1) << 5, 12)
            return J(1 if f == 1 else 0, i)
        if f == 2: return I(0x13, rd, 0, 0, im)
        if f == 3:
            if im == 0: return None
            if rd == 2:
                return I(0x13, 2, 0, 2, sx((c >> 12 & 1) << 9 | (c >> 6 & 1) << 4 | (c >> 5 & 1) << 6 | (c >> 3 & 3) << 7 | (c >> 2 & 1) << 5, 10))
            return (im << 12 & M) | rd << 7 | 0x37
        if f == 4:
            k = c >> 10 & 3
            if k < 2: return None if c >> 12 & 1 else I(0x13, sp, 5, sp, r2 | (0x400 if k else 0))
            if k == 2: return I(0x13, sp, 7, sp, im)
            if c >> 12 & 1: return None
            return [R(0x33, sp, 0, sp, rp, 32), R(0x33, sp, 4, sp, rp, 0), R(0x33, sp, 6, sp, rp, 0), R(0x33, sp, 7, sp, rp, 0)][c >> 5 & 3]
        i = sx((c >> 12 & 1) << 8 | (c >> 10 & 3) << 3 | (c >> 5 & 3) << 6 | (c >> 3 & 3) << 1 | (c >> 2 & 1) << 5, 9)
        return B(f & 1, sp, i)
    if f == 0: return None if c >> 12 & 1 else I(0x13, rd, 1, rd, r2)
    if f == 2: return I(3, rd, 2, 2, (c >> 12 & 1) << 5 | (c >> 4 & 7) << 2 | (c >> 2 & 3) << 6) if rd else None
    if f == 4:
        if c >> 12 & 1:
            if r2: return R(0x33, rd, 0, rd, r2, 0)
            return I(0x67, 1, 0, rd, 0) if rd else 0x00100073
        if r2: return R(0x33, rd, 0, 0, r2, 0)
        return I(0x67, 0, 0, rd, 0) if rd else None
    if f == 6: return ST(2, 2, r2, (c >> 9 & 15) << 2 | (c >> 7 & 3) << 6)
    return None
