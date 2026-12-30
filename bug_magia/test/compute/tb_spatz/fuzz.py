#!/usr/bin/env python3
"""Random vector programs on the RTL and on Spike, compared on memory and registers.

fuzz.py <OLD|NEW> <first seed> <count> [class,class,...] [plusargs]
A failing program is reduced to the instructions that matter.
"""
import os
import random
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPIKE = HERE + "/bin/spike"
ISA = "rv32gcv_zfh"
VARIANT, SEED, COUNT = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
CLASSES = sys.argv[4].split(",") if len(sys.argv) > 4 else ["int", "fp", "ld", "st"]
PLUS = sys.argv[5:]
WORK = os.environ.get("FUZZ_DIR", f"{HERE}/fuzz_{VARIANT}")
os.makedirs(WORK, exist_ok=True)

HEAD = """
    .section .text.start, "ax"
    .globl _start
_start:
    la t0, trap
    csrw mtvec, t0
    li t0, 0x6600
    csrs mstatus, t0
    li s0, 0x20001000
    li s1, 0x20002000
    li s2, 0x20003000
    vsetvli t0, x0, e32, m8, ta, ma
    vle32.v v0, (s0)
    addi t1, s0, 256
    vle32.v v8, (t1)
    addi t1, s0, 512
    vle32.v v16, (t1)
    addi t1, s0, 768
    vle32.v v24, (t1)
    flh ft0, 0(s0)
    flh ft1, 2(s0)
    li a0, 12345
    li t1, 300
9:  addi t1, t1, -1
    bnez t1, 9b
"""
TAIL = """
    fence
    vsetvli t0, x0, e32, m1, ta, ma
    vmv.x.s t0, v0
    addi t0, t0, 0
    li t1, 300
9:  addi t1, t1, -1
    bnez t1, 9b
    vsetvli t0, x0, e32, m8, ta, ma
    vse32.v v0, (s2)
    addi t1, s2, 256
    vse32.v v8, (t1)
    addi t1, s2, 512
    vse32.v v16, (t1)
    addi t1, s2, 768
    vse32.v v24, (t1)
    fence
    li t1, 1024
    add t1, s2, t1
    sw a0, 0(t1)
    fsh ft2, 4(t1)
    li t1, 300
9:  addi t1, t1, -1
    bnez t1, 9b
end:
    li t0, 1
    la t1, tohost
    sw t0, 0(t1)
1:  j 1b
    .balign 4
trap:
    csrr t0, mepc
    li t1, 0x20003500
    sw t0, 0(t1)
    j end
    .section .data
    .globl tohost, fromhost, begin_signature, end_signature
tohost:   .word 0, 0
fromhost: .word 0, 0
    .balign 4096
begin_signature:
"""


def data(rng):
    w = []
    for _ in range(1024):  # Region s0: small half precision numbers
        a, b = [(rng.getrandbits(1) << 15) | (rng.randint(12, 17) << 10) | rng.getrandbits(10) for _ in range(2)]
        w.append(a | b << 16)
    ints = [0x0000, 0x3C00, 0x4000, 0x4200, 0xBC00, 0xC000, 0x4400]
    for i in range(1024):  # Region s1: small integers in half precision
        w.append(rng.choice(ints) | rng.choice(ints) << 16)
    perm = rng.sample(range(512), 512)  # Different byte offsets at s2 + 0x600, unordered stores need them
    return w + [0] * 384 + [2 * a | 2 * b << 16 for a, b in zip(perm[::2], perm[1::2])] + [0] * 384


def program(rng, n):
    prog, sew, lmul, room = [], 16, 1, 0

    def cfg():
        nonlocal sew, lmul, room
        sew = rng.choice([16, 16, 16, 32, 8]) if "sew" in CLASSES else 16
        if "lmul" in CLASSES:
            lmul = rng.choice([1, 2, 4])
        vlmax = 256 // sew * lmul
        vl = rng.choice([vlmax, vlmax, rng.randint(1, vlmax)])
        if "cmp" in CLASSES: vl = max(8, vl & ~7) if vlmax >= 8 else vlmax
        room = vlmax - vl
        return f"li t0, {vl}\n vsetvli t0, t0, e{sew}, m{lmul}, tu, mu"

    prog.append(cfg())
    pool = rng.sample([4, 8, 12, 16, 20, 24, 28], 4)

    def r(l=None):
        l = l or lmul
        if "over" in CLASSES:
            return rng.choice(pool) + (rng.randrange(0, 4, l) if l < 4 else 0)
        return rng.choice(pool)

    def mask():
        return ", v0.t" if "mask" in CLASSES and rng.random() < 0.3 else ""

    while len(prog) < n:
        c = rng.choice(CLASSES)
        d, a, b, m = r(), r(), r(), mask()
        vf = sew in (16, 32)
        t = None
        if c in ("lmul", "sew", "cfg"):
            t = cfg()
        elif c == "int":
            o = rng.choice(["vadd.vv", "vsub.vv", "vand.vv", "vxor.vv", "vmul.vv", "vmax.vv", "vminu.vv", "vmacc.vv", "vadd.vi", "vadd.vx", "vsra.vi", "vmv.v.v", "vmulh.vv"])
            if o == "vmacc.vv": t = f"{o} v{d}, v{a}, v{b}{m}"
            elif o == "vmerge.vvm": t = f"{o} v{d}, v{a}, v{b}, v0" if "mask" in CLASSES else None
            elif o.endswith(".vi"): t = f"{o} v{d}, v{a}, 3{m}"
            elif o.endswith(".vx"): t = f"{o} v{d}, v{a}, s1{m}"
            elif o == "vmv.v.v": t = f"{o} v{d}, v{a}"
            else: t = f"{o} v{d}, v{a}, v{b}{m}"
        elif c == "fp" and vf:
            o = rng.choice(["vfadd.vv", "vfsub.vv", "vfmul.vv", "vfmacc.vv", "vfnmsac.vv", "vfmsac.vv", "vfadd.vf", "vfmul.vf", "vfmacc.vf", "vfrsub.vf"])
            if sew != 16 and o.endswith("vf"): continue
            if "ma" in o: t = f"{o} v{d}, {'ft0' if o.endswith('vf') else f'v{a}'}, v{b}{m}"
            elif o.endswith("nmsac.vv") or o.endswith("msac.vv"): t = f"{o} v{d}, v{a}, v{b}{m}"
            else: t = f"{o} v{d}, v{a}, {'ft1' if o.endswith('vf') else f'v{b}'}{m}"
        elif c == "fpnc" and vf:
            o = rng.choice(["vfmin.vv", "vfmax.vv", "vfsgnj.vv", "vfsgnjx.vv", "vfcvt.x.f.v", "vfcvt.f.x.v"])
            t = f"{o} v{d}, v{a}{m}" if "cvt" in o else f"{o} v{d}, v{a}, v{b}{m}"
        elif c in ("ld", "st"):
            e = sew
            off = rng.randrange(0, 2048 - 256 * lmul // 8 * 1 * 1 - 256, e // 8)
            if "align" in CLASSES: off &= ~15
            reg = rng.choice(["s0", "s1"]) if c == "ld" else "s0"
            t = f"addi t1, {reg}, {off}\n v{'l' if c == 'ld' else 's'}e{e}.v v{d}, (t1){m}"
        elif c in ("lds", "sts"):
            st = rng.choice([sew // 8, 2 * sew // 8, 3 * sew // 8, 6])
            st = st // (sew // 8) * (sew // 8) or sew // 8
            vlmax = 256 // sew * lmul
            off = rng.randrange(0, max(4, 2048 - st * vlmax), sew // 8)
            t = f"addi t1, s0, {off}\n li t2, {st}\n v{c[0]}se{sew}.v v{d}, (t1), t2{m}"
        elif c in ("ldx", "stx") and sew == 16:
            t = f"li t1, {0x20003600 + 2 * rng.randrange(512 - 16 * lmul)}\n vle16.v v{a}, (t1)" if c == "stx" else f"li t2, 0x3fe\n vand.vx v{a}, v{a}, t2"
            t += f"\n v{'lu' if c == 'ldx' else 'su'}xei16.v v{d if d != a else pool[(pool.index(a) + 1) % 4] if a in pool else 0}, (s0), v{a}{m}"
        elif c == "sld":
            o = rng.choice(["vslideup.vi", "vslidedown.vi", "vslide1down.vx", "vslide1up.vx", "vslidedown.vx"])
            if "up" in o and d == a: continue
            if o.startswith("vslidedown") and "sldover" not in CLASSES and not room: continue
            amt = rng.randint(0, 20)
            if o.startswith("vslidedown") and "sldover" not in CLASSES: amt = min(amt, room)
            t = f"li t2, {amt}\n {o} v{d}, v{a}, {amt if o.endswith('.vi') else 't2'}{m if '1' not in o else ''}"
        elif c == "redi":
            o = rng.choice(["vredsum.vs", "vredmax.vs", "vredand.vs", "vredminu.vs"])
            t = f"{o} v{d}, v{a}, v{b}"
        elif c == "redf" and vf:
            o = rng.choice(["vfredmax.vs", "vfredmin.vs"])
            t = f"{o} v{d}, v{a}, v{b}"
        elif c == "redld" and sew == 16:  # Reduction chained on a load, exact in any order
            off = rng.randrange(0, 1024, 2)
            t = f"addi t1, s1, {off}\n vmv.s.x v{b}, x0\n vle16.v v{a}, (t1)\n vfredusum.vs v{d}, v{a}, v{b}" if a != b else None
        elif c == "wid" and sew == 16 and lmul <= 2:
            o = rng.choice(["vwadd.vv", "vwmul.vv", "vfwadd.vv", "vfwmul.vv", "vwmacc.vv", "vfwmacc.vv"])
            d2 = rng.choice(pool)
            if any(d2 <= x < d2 + 2 * lmul for x in (a, b)): continue
            if o == "vwadd.wv":
                a = rng.choice(pool)
                if d2 <= b < d2 + 2 * lmul: continue
            t = f"{o} v{d2}, v{a}, v{b}"
        elif c == "nar" and sew == 16 and lmul <= 2:
            o = rng.choice(["vfncvt.f.f.w"])
            a = rng.choice(pool)
            if a <= d < a + 2 * lmul: continue
            t = f"{o} v{d}, v{a}" + (", 5" if o == "vnsrl.wi" else "")
        elif c == "cmp" and vf:
            o = rng.choice(["vmfle.vv", "vmflt.vv", "vmfeq.vv"])
            t = f"{o} v0, v{a}, v{b}"
        elif c == "mvx":
            t = rng.choice([f"vmv.x.s t3, v{a}\n add a0, a0, t3", "mul t3, a0, a0\n add a0, a0, t3", f"vmv.s.x v{d}, a0"])
        elif c == "vl0":
            t = f"vsetvli x0, x0, e{sew}, m{lmul}, tu, mu\n csrr t2, vl\n vsetivli x0, 0, e{sew}, m{lmul}, tu, mu\n vadd.vv v{d}, v{a}, v{b}\n vsetvli x0, t2, e{sew}, m{lmul}, tu, mu"
        if t:
            prog.append(t)
    return prog


def run(prog, dat, tag):
    base = f"{WORK}/{tag}"
    with open(base + ".S", "w") as f:
        f.write(HEAD + "\n".join(f"    {x}" for x in prog) + TAIL + "\n".join(f"    .word 0x{x:08x}" for x in dat) + "\nend_signature:\n")
    r = subprocess.run(["clang", "--target=riscv32-unknown-elf", "-march=rv32imafzfh_zve32f_zvfh_zvl256b", "-mabi=ilp32f", "-nostdlib",
                        "-fuse-ld=lld", "-Wl,-T," + HERE + "/fuzz.ld", base + ".S", "-o", base + ".elf"], capture_output=True, text=True)
    if r.returncode:
        return "ASM " + r.stderr[:300]
    r = subprocess.run([SPIKE, "--isa=" + ISA, "--varch=vlen:256,elen:32", "-m0x20000000:0x100000,0x8c000000:0x100000", "--pc=0x8c000000", "+signature=" + base + ".sig",
                        "+signature-granularity=4", base + ".elf"], capture_output=True, text=True, timeout=60)
    ref = [int(x, 16) for x in open(base + ".sig").read().split()]
    if ref[0x2500 // 4]:
        return "SPIKETRAP %08x" % ref[0x2500 // 4]
    for sec, out in ((".text", ".hex"), (".data", ".l1")):
        subprocess.run(["llvm-objcopy", "-O", "binary", "-j", sec, base + ".elf", base + ".bin"], check=True)
        b = open(base + ".bin", "rb").read()
        b += b"\0" * (-len(b) % 4)
        open(base + out, "w").write("\n".join("%08x" % x for x, in struct.iter_unpack("<I", b)) + "\n")
    r = subprocess.run([f"{HERE}/obj_{VARIANT}/Vtb", f"+hex={base}.hex", f"+l1hex={base}.l1", f"+dump={base}.out", "+timeout=200000"] + PLUS, capture_output=True, text=True)
    if "DONE" not in r.stdout:
        return "HANG " + r.stdout[r.stdout.find("TIMEOUT"):][:24].strip()
    got = [int(x, 16) for x in open(base + ".out").read().split() if not x.startswith(("//", "@"))]
    bad = [i for i, (x, y) in enumerate(zip(got, ref)) if x != y]
    if bad:
        if got[0x2500 // 4]: return f"RTLTRAP {got[0x2500 // 4]:08x}"
        i = bad[0]
        where = f"v{(i - 2048) // 8} word {(i - 2048) % 8}" if 2048 <= i < 2304 else "a0/ft2" if i < 2306 and i >= 2304 else f"mem +{i * 4:x}"
        return f"DIFF {len(bad)} words, first {where}: rtl {got[i]:08x} spike {ref[i]:08x}"
    return None



if __name__ == "__main__":
    fails = 0
    for seed in range(SEED, SEED + COUNT):
        rng = random.Random(seed)
        dat = data(rng)
        prog = program(rng, int(os.environ.get("FUZZ_LEN", "30")))
        res = run(prog, dat, f"s{seed}")
        if not res:
            continue
        fails += 1
        print(f"== seed {seed}: {res}", flush=True)
        if fails <= int(os.environ.get("FUZZ_SHRINK", "3")) and not res.startswith(("ASM", "SPIKE")):
            kind = res.split()[0]
            changed = True
            while changed:
                changed = False
                for i in range(len(prog) - 1, 0, -1):
                    t = prog[:i] + prog[i + 1:]
                    x = run(t, dat, f"m{seed}")
                    if x and x.split()[0] == kind:
                        prog, res, changed = t, x, True
            run(prog, dat, f"m{seed}")
            print("   ", res)
            for x in prog:
                print("      ", x.replace("\n", ";"))
    print(f"{VARIANT} {','.join(CLASSES)} {' '.join(PLUS)}: {fails} of {COUNT} programs fail")
