#!/usr/bin/env python3
"""Random vector instructions with their numpy result, written as a C program (vec.c)."""
import random
import sys

import numpy as np

np.seterr(all="ignore")
random.seed(int(sys.argv[1]) if len(sys.argv) > 1 else 1)
H, S, B = np.float16, np.float32, np.float64
SPEC = [0x0000, 0x8000, 0x3C00, 0xBC00, 0x7C00, 0xFC00, 0x7E00, 0x0001, 0x03FF, 0x0400, 0x7BFF, 0x83FF]


def h(n, special):
    r = [random.choice(SPEC) if special and random.random() < 0.3 else
         (random.getrandbits(1) << 15) | (random.randint(8, 21) << 10) | random.getrandbits(10) for _ in range(n)]
    return np.array(r, np.uint16)


def f(x):
    return x.view(H)


def canon(x):
    if x.dtype == H:
        u = x.view(np.uint16).copy(); u[np.isnan(x)] = 0x7E00; return u
    if x.dtype == S:
        u = x.view(np.uint32).copy(); u[np.isnan(x)] = 0x7FC00000; return u
    return x


def fma(a, b, c, t):
    # The product of two halves is exact in double, and so is the sum up to a sticky far below the target
    return (a.astype(B) * b.astype(B) + c.astype(B)).astype(t)


def fmin(a, b):
    r = np.where(a < b, a, b); r = np.where((a == b) & np.signbit(a), a, r)
    return np.where(np.isnan(a), b, np.where(np.isnan(b), a, r)).astype(H)


def fmax(a, b):
    r = np.where(a > b, a, b); r = np.where((a == b) & ~np.signbit(a), a, r)
    return np.where(np.isnan(a), b, np.where(np.isnan(b), a, r)).astype(H)


OPS = {
    "vfadd.vv v8,v2,v4": lambda a, b, d: f(a) + f(b),
    "vfsub.vv v8,v2,v4": lambda a, b, d: f(a) - f(b),
    "vfmul.vv v8,v2,v4": lambda a, b, d: f(a) * f(b),
    "vfmin.vv v8,v2,v4": lambda a, b, d: fmin(f(a), f(b)),
    "vfmax.vv v8,v2,v4": lambda a, b, d: fmax(f(a), f(b)),
    "vfsgnjn.vv v8,v2,v4": lambda a, b, d: f((a & 0x7FFF) | (~b & 0x8000)),
    "vfsgnjx.vv v8,v2,v4": lambda a, b, d: f(a ^ (b & 0x8000)),
    "vfmacc.vv v8,v2,v4": lambda a, b, d: fma(f(a), f(b), f(d), H),
    "vfnmsac.vv v8,v2,v4": lambda a, b, d: fma(-f(a), f(b), f(d), H),
    "vfmsac.vv v8,v2,v4": lambda a, b, d: fma(f(a), f(b), -f(d), H),
    "vfnmacc.vv v8,v2,v4": lambda a, b, d: fma(-f(a), f(b), -f(d), H),
    "vfmadd.vv v8,v2,v4": lambda a, b, d: fma(f(d), f(a), f(b), H),
    "vfwadd.vv v8,v2,v4": lambda a, b, d: f(a).astype(S) + f(b).astype(S),
    "vfwsub.vv v8,v2,v4": lambda a, b, d: f(a).astype(S) - f(b).astype(S),
    "vfwmul.vv v8,v2,v4": lambda a, b, d: f(a).astype(S) * f(b).astype(S),
    "vfcvt.rtz.x.f.v v8,v2": lambda a, b, d: np.array(
        [32767 if np.isnan(x) else int(np.clip(np.trunc(np.nan_to_num(x.astype(B), posinf=1e9, neginf=-1e9)), -32768, 32767)) for x in f(a)], np.int64).astype(np.uint16),
    "vfcvt.f.x.v v8,v2": lambda a, b, d: a.view(np.int16).astype(H),
    "vadd.vv v8,v2,v4": lambda a, b, d: a + b,
    "vmul.vv v8,v2,v4": lambda a, b, d: a * b,
    "vsub.vv v8,v2,v4": lambda a, b, d: a - b,
    "vmax.vv v8,v2,v4": lambda a, b, d: np.maximum(a.view(np.int16), b.view(np.int16)).view(np.uint16),
    "vsra.vi v8,v2,3": lambda a, b, d: (a.view(np.int16) >> 3).view(np.uint16),
    "vwmul.vv v8,v2,v4": lambda a, b, d: (a.view(np.int16).astype(np.int32) * b.view(np.int16)).view(np.uint32),
    "vwadd.vv v8,v2,v4": lambda a, b, d: (a.view(np.int16).astype(np.int32) + b.view(np.int16)).view(np.uint32),
    "vmacc.vv v8,v2,v4": lambda a, b, d: d + a * b,
}
RED = {
    "vfredusum.vs v8,v2,v4": 0, "vfredmax.vs v8,v2,v4": 1, "vfredmin.vs v8,v2,v4": 2, "vredsum.vs v8,v2,v4": 3,
}

out = ['#include "t.h"',
       "static uint16_t a[64], b[64], d[64]; static uint32_t r[64];",
       "static void cp(uint16_t *p, const uint16_t *q, int n) { for (int i = 0; i < n; i++) p[i] = q[i]; }",
       "static uint32_t cn(uint32_t x, int w) { if (w == 4) return (x & 0x7fffffff) > 0x7f800000 ? 0x7fc00000 : x; return (x & 0x7fff) > 0x7c00 ? 0x7e00 : x; }",
       "int main(void) {"]
k = 0
for rep in range(2):
    for op, fn in OPS.items():
        k += 1
        n = random.randint(1, 32) if rep else 32
        a, b, d = h(n, True), h(n, True), h(n, True)
        e = canon(fn(a, b, d)); w = e.dtype.itemsize; isf = "vf" == op[:2] and "x.f" not in op
        arr = lambda x: "{" + ",".join("0x%x" % v for v in x) + "}"
        ty = "uint32_t" if w == 4 else "uint16_t"
        out.append(f"{{ static const uint16_t A[]={arr(a)},BB[]={arr(b)},D[]={arr(d)}; static const {ty} E[]={arr(e)};")
        out.append(f" cp(a,A,{n}); cp(b,BB,{n}); cp(d,D,{n}); for (int i=0;i<64;i++) r[i]=0x5a5a5a5a; asm volatile(\"fence\");")
        out.append(f' asm volatile("vsetvli zero,%0,e16,m2,ta,ma\\n vle16.v v2,(%1)\\n vle16.v v4,(%2)\\n vle16.v v8,(%3)\\n fence\\n {op}\\n fence\\n vsetvli zero,%0,e{8*w},m{w},ta,ma\\n vse{8*w}.v v8,(%4)\\n fence" :: "r"({n}),"r"(a),"r"(b),"r"(d),"r"(r) : "memory");')
        g = f"cn((({ty}*)r)[i],{w})" if isf else f"(({ty}*)r)[i]"
        out.append(f" for (volatile int j=0;j<20;j++); for (int i=0;i<{n};i++) if ({g}!=E[i]) {{ errors++; OUT(0xE0000000|{k}<<8|i); OUT(a[i]<<16|b[i]); OUT({g}); OUT(E[i]); break; }} }} // {k}: {op} vl {n}")
for n in list(range(1, 33)):
    for op, kind in RED.items():
        k += 1
        # Small integers, so the sum is exact in any order
        x = np.array([random.randint(-20, 20) for _ in range(n)]); s = random.randint(-9, 9)
        if kind == 3:
            a = x.astype(np.int16).view(np.uint16); s0 = s & 0xFFFF; e = int(x.sum() + s) & 0xFFFF
        else:
            a = x.astype(H).view(np.uint16); s0 = int(np.array([s], H).view(np.uint16)[0])
            v = [x.sum() + s, max(x.max(), s), min(x.min(), s)][kind]
            e = int(np.array([v], H).view(np.uint16)[0])
        out.append(f"{{ static const uint16_t A[]={{{','.join('0x%x' % v for v in a)}}}; cp(a,A,{n}); b[0]={s0}; r[0]=0; asm volatile(\"fence\");")
        out.append(f' asm volatile("vsetvli zero,%0,e16,m2,ta,ma\\n vle16.v v2,(%1)\\n vle16.v v4,(%2)\\n fence\\n {op}\\n fence\\n vsetvli zero,%4,e16,m2,ta,ma\\n vse16.v v8,(%3)\\n fence" :: "r"({n}),"r"(a),"r"(b),"r"(r),"r"(1) : "memory");')
        out.append(f" for (volatile int j=0;j<20;j++); if ((uint16_t)r[0]!={e}) {{ errors++; OUT(0xE0000000|{k}<<8|{n}); OUT(r[0]); OUT({e}); }} }} // {k}: {op} vl {n}")
out.append("return errors; }")
open("vec.c", "w").write("\n".join(out) + "\n")
