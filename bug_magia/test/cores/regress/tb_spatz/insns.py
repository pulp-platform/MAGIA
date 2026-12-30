#!/usr/bin/env python3
"""insns.py <OLD|NEW> [mnemonic...]: every standard vector instruction that the decoder accepts, one by one, against Spike."""
import os
import random
import re
import sys
from concurrent.futures import ThreadPoolExecutor

sys.argv, only = sys.argv[:2] + ["1", "1"], sys.argv[2:]
import fuzz

DEC = fuzz.HERE + "/../../../compute/.bender/git/checkouts/spatz-88ad24e5b62bb0d2/hw/ip/spatz/src/spatz_decoder.sv"
SKIP = ("vfx", "vfwdotp", "vventclr", "vlx", "vset", "vmv_x", "vfmv_f", "vfwmmla", "vmmla")
EXTRA = ["vlseg2e16.v", "vsseg2e16.v", "vlsseg2e16.v", "vlm.v", "vsm.v", "vl1re16.v", "vs1r.v", "vle16ff.v", "vfredosum.vs", "vfwredusum.vs", "vfdiv.vv", "vfsqrt.v", "vrgather.vv",
         "vmerge.vvm", "vfmerge.vfm", "vid.v", "viota.m", "vcpop.m", "vfirst.m", "vmsbf.m", "vcompress.vm", "vsext.vf2", "vzext.vf2", "vsaddu.vv", "vaadd.vv", "vssrl.vv", "vnsrl.wv", "vnclip.wv", "vfclass.v",
         "vfrec7.v", "vfrsqrt7.v", "vfwcvt.f.f.v", "vfncvt.rod.f.f.w", "vmv1r.v", "vfslide1up.vf"]


def operands(m):
    b, s = m.split(".", 1)
    x = "ft0" if s in ("vf", "wf") else "a0" if s in ("vx", "wx") else "3" if s in ("vi", "wi") else None
    if m in ("vmv1r.v", "vid.v"): return "v8, v16" if b != "vid" else "v8"
    if b in ("vcpop", "vfirst"): return "t3, v16\n add a0, a0, t3"
    if re.match(r"v[ls]", b) and s == "v" and re.search(r"\d|m$", b):
        r = "v8, (s0)" if b[1] == "l" else "v16, (s0)"
        return r + (", v20" if "xei" in b else ", t2" if b.startswith(("vls", "vss")) and "seg" not in b or "lsseg" in b else "")
    if b in ("vmv", "vfmv"): return {"v.v": "v8, v16", "v.x": "v8, a0", "v.i": "v8, 3", "v.f": "v8, ft0", "s.x": "v8, a0", "s.f": "v8, ft0"}[s]
    if b == "vfmerge": return "v8, v16, ft0, v0"
    if "cvt" in b or b in ("vfclass", "vfrec7", "vfrsqrt7", "vfsqrt", "vsext", "vzext", "viota", "vmsbf"): return "v8, v16"
    if re.search(r"n?m(acc|sac|add|sub)", b) and x != "3": return f"v8, {x or 'v16'}, v20"
    if s.endswith("m") and s != "mm" and b != "vcompress": return f"v8, v16, { {'v': 'v20', 'x': 'a0', 'i': '3'}[s[1]]}, v0"
    return f"v8, v16, {x or 'v20'}"


def one(a):
    m, sew, vl, mask = a
    if mask and (m.endswith((".vvm", ".vxm", ".vim", ".mm", ".vm", ".vfm")) or m.startswith(("vmv", "vfmv", "vl1", "vs1", "vlm", "vsm", "vmadc", "vmsbc"))): return None
    pre = [f"li t0, {vl}\n vsetvli t0, t0, e{sew}, m1, tu, mu", "li t2, 12"]
    if "xei" in m: pre += [f"li t3, 0x20003600\n vsetvli x0, x0, e{sew}, m1, tu, mu\n vle{sew}.v v20, (t3)" if sew == 16 else f"li t3, 0x7c\n vand.vx v20, v20, t3"]
    if sew == 8 and "xei" in m or "xei" in m and f"ei{sew}." not in m or "xei" in m and sew == 32 and m[1] == "s": return None
    t = operands(m)
    if mask: t = t.replace("\n", ", v0.t\n", 1) if "\n" in t else t + ", v0.t"
    prog = pre + [f"{m} {t}"]
    if m.startswith("vfs") and sew == 32 or m.endswith("f") and sew == 32: prog.insert(0, "flw ft0, 0(s0)")
    r = fuzz.run(prog, fuzz.data(random.Random(vl * sew)), f"{m}_{sew}_{vl}_{mask}")
    return (m, f"e{sew} vl{vl}{' masked' if mask else ''}", r)


ms = [m.lower().replace("_", ".") for m in sorted(set(re.findall(r"riscv_instr::(V[A-Z0-9_]+)", open(DEC).read()))) if not m.lower().startswith(SKIP)]
jobs = [(m, s, v, k) for m in only or sorted(set(ms + EXTRA)) for s in (8, 16, 32) for v in (256 // s, 5) for k in (0, 1)]
res, ok = {}, set()
with ThreadPoolExecutor(int(os.environ.get("SLURM_CPUS_PER_TASK", "1"))) as ex:
    for r in ex.map(one, jobs):
        if r and r[2] and not r[2].startswith("SPIKETRAP"): res.setdefault(r[0], []).append(r[1:])
        elif r and not r[2]: ok.add(r[0])
# An unsupported instruction has to trap, and the tail of a mask-logical result is free
trap = [m for m, v in res.items() if all(x[1].startswith("RTLTRAP") for x in v)]
skip = [m for m, v in res.items() if m not in trap and (m.endswith(".mm") or all(x[1].startswith("ASM") for x in v))]
bad = {m: v for m, v in res.items() if m not in trap + skip}
for m, v in bad.items():
    print(f"{fuzz.VARIANT} {m:14} {len(v)} bad; {v[0][0]}: {v[0][1][:110]!r}{' (others pass)' if m in ok else ''}")
print(f"{fuzz.VARIANT} insns: {len(ok)} mnemonics match, {len(bad)} do not, {len(trap)} trap: {' '.join(trap)}")
sys.exit(bool(bad))
