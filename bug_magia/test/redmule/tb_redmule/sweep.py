# Copyright 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Author: Luca Balboni, Fondazione Chips-IT
"""Random jobs on RedMulE against the bit-true model.

sweep.py <OLD|NEW> [--n jobs] [--seed s] [--job "op,M,N,K[,fmt[,offs[,align]]]"]... [--gap pct len] [--queue q]
Every job has its own random memory image, and the whole region is compared, so a write outside Z is seen too.
"""
import argparse
import os
import subprocess
import sys
import tempfile

import numpy as np

import model

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = 0x00010000


class Job:
    def __init__(self, op, m, n, k, fmt=1, offs=0, align=0, special=False, dense=False):
        self.op, self.m, self.n, self.k, self.fmt, self.offs, self.align = op, m, n, k, fmt, offs, align
        self.special, self.dense = special, dense

    def __str__(self):
        return f"{model.OPS[self.op]} M={self.m} N={self.n} K={self.k} fmt={self.fmt} offs={self.offs} align={self.align}"

    def values(self, rng, shape):
        if self.special:
            return rng.integers(0, 65536, shape, dtype=np.uint16)
        v = rng.normal(0, 1, shape) * 2.0 ** rng.integers(-3, 3, shape)
        return v.astype(np.float16).view(np.uint16)

    def place(self, buf, at, data):
        """Rows of data at byte at. In FP8 the engine keeps the FP16 strides: 16 elements in the first half of 32 bytes."""
        rows, cols = data.shape
        for r in range(rows):
            for c in range(cols):
                a = self.where(at, cols, r, c)
                if self.fmt == model.FP16:
                    buf[a], buf[a + 1] = data[r, c] & 255, data[r, c] >> 8
                else:
                    buf[a] = data[r, c]

    def where(self, at, cols, r, c):
        if self.fmt == model.FP16:
            return at + 2 * (r * cols + c)
        if self.dense:
            return at + r * cols + c
        return at + 2 * (r * cols + c // 16 * 16) + c % 16

    def build(self, rng, start):
        """Image of the job from byte start, returns (first, last byte, image, expected, mask of the compared bytes)."""
        size = lambda a, b: 2 * a * b + 64
        gap = lambda: 4 * int(rng.integers(8, 20)) + self.align
        self.x = start + gap()
        self.w = (self.x + size(self.m, self.n) + 3) // 4 * 4 + gap()
        self.z = (self.w + size(self.n, self.k) + 3) // 4 * 4 + gap()
        end = (self.z + size(self.m, self.k) + 128) // 4 * 4
        buf = np.zeros(end + 1200, np.uint8)
        # Noise around the operands, NaN and infinities included
        buf[start:] = rng.integers(0, 256, len(buf) - start, dtype=np.uint8)
        if self.fmt == model.FP16:
            x, w, y = (self.values(rng, s) for s in ((self.m, self.n), (self.n, self.k), (self.m, self.k)))
            gx, gw, gy = x, w, y
        else:
            x, w, y = (model.narrow(self.values(rng, s), self.fmt) for s in ((self.m, self.n), (self.n, self.k), (self.m, self.k)))
            gx, gw, gy = (model.widen(v, self.fmt) for v in (x, w, y))
        self.place(buf, self.x, x)
        self.place(buf, self.w, w)
        self.place(buf, self.z, y)
        exp = buf.copy()
        r = model.compute(self.op, gx, gw, gy)
        self.place(exp, self.z, r if self.fmt == model.FP16 else model.narrow(r, self.fmt))
        mask = np.ones(len(buf), bool)
        if self.fmt != model.FP16 and not self.dense:
            # The unused half of each block belongs to Z, its content is free
            for row in range(self.m):
                a = self.z + 2 * row * self.k
                mask[a:a + 2 * self.k] = False
            for row in range(self.m):
                for c in range(self.k):
                    mask[self.where(self.z, self.k, row, c)] = True
        self.buf, self.exp, self.mask, self.start, self.end = buf, exp, mask, start, end
        return end

    def config(self, commit="0"):
        return [f"W 20 {self.k << 16 | self.m:x}", f"W 24 {self.fmt << 25 | self.fmt << 23 | self.op << 20 | self.n:x}", "W 28 0",
                f"W 2c {self.x:x}", f"W 30 {self.w:x}", f"W 34 {self.z:x}", f"W 3c {self.offs:x}", f"W 0 {commit}"]

    def check(self, got):
        """Differences as text, zeros of different sign are counted apart."""
        a, b = got[self.start:self.end], self.exp[self.start:self.end]
        bad = np.flatnonzero((a != b) & self.mask[self.start:self.end]) + self.start
        if len(bad) == 0:
            return None
        lo, hi = self.z, self.where(self.z, self.k, self.m - 1, self.k - 1) + (2 if self.fmt == model.FP16 else 1)
        out = [i for i in bad if not lo <= i < hi]
        if self.fmt == model.FP16:
            el = sorted({(i - lo) // 2 for i in bad if lo <= i < hi})
            pick = lambda src, e: int(src[lo + 2 * e]) | int(src[lo + 2 * e + 1]) << 8
            diff = [(divmod(e, self.k), pick(got, e), pick(self.exp, e)) for e in el]
            zero = sum((g | w) & 0x7FFF == 0 for _, g, w in diff)
            if not out and zero == len(diff):
                return f"ZERO {zero} sign"
            diff = [d for d in diff if (d[1] | d[2]) & 0x7FFF]
            s = " ".join(f"Z[{r}][{c}]={g:04x}!={w:04x}" for (r, c), g, w in diff[:3])
        else:
            diff = [i for i in bad if lo <= i < hi]
            s = " ".join(f"@{i:x}={got[i]:02x}!={self.exp[i]:02x}" for i in diff[:3])
        return f"BAD {len(diff)} of {self.m * self.k} outside {len(out)} {s}"


def write_hex(path, buf, start, end):
    w = buf[start:end + 1024 // 4 * 4].view("<u4")
    with open(path, "w") as f:
        f.write(f"@{start // 4:x}\n" + "\n".join(f"{v:08x}" for v in w) + "\n")


def read_hex(path, start, size):
    buf = np.zeros(size + 8, np.uint8)
    v = np.array([int(t, 16) for t in open(path).read().split() if t[0] not in "/@"], np.uint32)
    buf[start:start + 4 * len(v)] = v.view(np.uint8)
    return buf


def run(version, cmds, extra=()):
    obj = f"{HERE}/obj_{version}{'_vcd' if any('vcd' in e for e in extra) else ''}/Vtb"
    with tempfile.NamedTemporaryFile("w", suffix=".cmd", delete=False) as f:
        f.write("\n".join(cmds) + "\n")
    p = subprocess.run([obj, f"+cmd={f.name}", "+verilator+error+limit+1000000", *extra], capture_output=True, text=True)
    os.unlink(f.name)
    if p.returncode:
        print(p.stdout[-600:], p.stderr[-600:])
    return p.stdout


def batch(version, groups, gap=(0, 1), extra=(), timeout=60000, seed=1, verbose=False, after=20, late=None, acquire=False, abort=None, stall=None):
    """Run groups of queued jobs in one simulation, returns [(job, result)]."""
    cmds, d = [f"G {gap[0]} {gap[1]}"], tempfile.mkdtemp()
    for g, jobs in enumerate(groups):
        rng = np.random.default_rng((seed, g))
        at = BASE
        for j in jobs:
            at = j.build(rng, at)
        for i, j in enumerate(jobs):
            write_hex(f"{d}/i{g}_{i}.hex", j.buf, j.start, j.end)
            cmds.append(f"I {d}/i{g}_{i}.hex")
        cmds.append(f"H g{g}")
        if abort is not None:
            # A first copy of the job, cleared at a random time
            cmds += jobs[0].config() + [f"N {rng.integers(0, abort)}", "W 14 0", "N 10"] + [f"I {d}/i{g}_{i}.hex" for i in range(len(jobs))]
        cmds += ["Z", "F"]
        for i, j in enumerate(jobs):
            if acquire:
                cmds.append("A")
            cmds += j.config()
            if late:
                cmds.append(f"N {late}")
        if stall:
            for wait, length in zip(stall[g][::2], stall[g][1::2]):
                cmds += [f"N {wait}", f"S {length}"]
        for i, j in enumerate(jobs):
            cmds += [f"E {timeout}", f"N {after}", f"D {d}/e{g}_{i}.hex {j.start // 4:x} {j.end // 4 - 1:x}"]
        cmds += [f"Q {timeout}", "N 20"]
        for i, j in enumerate(jobs):
            cmds.append(f"D {d}/q{g}_{i}.hex {j.start // 4:x} {j.end // 4 - 1:x}")
        cmds += ["W 14 0", "N 20"]
    out = run(version, cmds, [f"+verilator+seed+{seed}", *extra])
    logs = {b.split("\n", 1)[0]: b for b in out.split("H g")[1:]}
    res = []
    for g, jobs in enumerate(groups):
        log = logs.get(str(g), "")
        ev = [l for l in log.splitlines() if l.startswith("E")]
        idle = "Q idle" in log
        for i, j in enumerate(jobs):
            r = []
            try:
                q = j.check(read_hex(f"{d}/q{g}_{i}.hex", j.start, len(j.buf)))
                e = j.check(read_hex(f"{d}/e{g}_{i}.hex", j.start, len(j.buf)))
            except FileNotFoundError:
                q = e = "no dump"
            if i >= len(ev) or "timeout" in ev[i]:
                r.append("HANG no event " + (ev[i] if i < len(ev) else ""))
            elif not idle:
                r.append("HANG busy")
            if q:
                r.append(q)
            elif e:
                r.append("EARLY event, " + e)
            if not r and "ASSERT" in log:
                r.append("ASSERT " + " ".join(sorted({l.split("[ASSERT FAILED] [")[1].split("]")[0].split("i_redmule_top.")[1] for l in log.splitlines() if "[ASSERT FAILED]" in l})))
            res.append((jobs, i, j, "; ".join(r), log))
    subprocess.run(["rm", "-r", d])
    return res


def report(res, verbose=False, limit=12):
    kinds = {}
    for jobs, i, j, r, log in res:
        kinds.setdefault((r.split() or ["pass"])[0] if r else "pass", []).append((jobs, i, j, r))
    print("  ".join(f"{k} {len(v)}" for k, v in sorted(kinds.items())))
    for k, v in kinds.items():
        if k == "pass" or (k == "ZERO" and not verbose):
            continue
        for jobs, i, j, r in sorted(v, key=lambda t: t[2].m * t[2].n * t[2].k)[:limit]:
            print(f"  [{i + 1}/{len(jobs)}] {j}: {r}")
    return kinds


def main():
    p = argparse.ArgumentParser()
    p.add_argument("version")
    p.add_argument("--n", type=int, default=100)
    p.add_argument("--seed", type=int, default=1)
    p.add_argument("--job", action="append")
    p.add_argument("--gap", type=int, nargs=2, default=(0, 1))
    p.add_argument("--queue", type=int, default=1)
    p.add_argument("--ops", default="0,1")
    p.add_argument("--fmt", default="1")
    p.add_argument("--max", type=int, default=40)
    p.add_argument("--offs", action="store_true")
    p.add_argument("--special", action="store_true")
    p.add_argument("--dense", action="store_true")
    p.add_argument("--even", action="store_true", help="sizes multiple of 4, addresses multiple of 4")
    p.add_argument("--late", type=int, help="cycles between two jobs of the queue")
    p.add_argument("--stall", type=int, nargs="+", help="memory stalls: cycles after the last commit or stall start, length, ...")
    p.add_argument("--acquire", action="store_true", help="wait for a job id before each job")
    p.add_argument("--abort", type=int, help="soft clear a first copy of each job after 0 to ABORT cycles")
    p.add_argument("--timeout", type=int, default=60000)
    p.add_argument("--vcd")
    p.add_argument("--window", type=int, nargs=2, help="cycles written in the VCD")
    a = p.parse_args()
    rng = np.random.default_rng(a.seed)
    jobs = []
    if a.job:
        for t in a.job:
            v = [int(s) for s in t.split(",")]
            jobs.append(Job(*v, special=a.special, dense=a.dense))
    else:
        for _ in range(a.n):
            m, n, k = (int(rng.choice([rng.integers(1, 10), rng.integers(1, a.max + 1), 8 * rng.integers(1, a.max // 8 + 1)])) for _ in range(3))
            if a.even:
                m, n, k = (4 * ((v + 3) // 4) for v in (m, n, k))
            offs = int(rng.integers(0, k)) if a.offs else 0
            al = 0 if a.even else 2 * int(rng.integers(0, 2))
            jobs.append(Job(int(rng.choice([int(o) for o in a.ops.split(",")])), m, n, k, int(rng.choice([int(f) for f in a.fmt.split(",")])),
                            offs, al, a.special, a.dense))
    groups = [jobs[i:i + a.queue] for i in range(0, len(jobs), a.queue)]
    res = batch(a.version, groups, tuple(a.gap), [f"+vcd={a.vcd}"] + ([f"+from={a.window[0]}", f"+to={a.window[1]}"] if a.window else []) if a.vcd else [], a.timeout, a.seed, late=a.late, acquire=a.acquire, abort=a.abort,
                stall=[a.stall] * len(groups) if a.stall else None)
    k = report(res)
    if a.job:
        print(res[0][4] if len(res) == 1 else "\n".join(r[4] for r in res if r[1] == 0))
    sys.exit(any(x not in ("pass", "ZERO") for x in k))


if __name__ == "__main__":
    main()
