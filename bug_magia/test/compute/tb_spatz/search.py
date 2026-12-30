import random, sys, os
name, lo = sys.argv[1], int(sys.argv[2])
sys.argv = ["x", os.environ.get("V", "OLD"), "1", "1"]
os.environ["FUZZ_DIR"] = os.environ["TMPDIR"] + f"/s_{name}_{lo}"
import fuzz
E16 = "li t0, 16\n vsetvli t0, t0, e16, m1, tu, mu"
n = 0
for s in range(lo, 100000, 8):
    r = random.Random(s); v = r.sample(range(1, 32), 12)
    ld = lambda x, b="s1", w="l": f"li t1, {r.randrange(0, 900) * 2}\n add t1, {b}, t1\n v{w}e16.v v{x}, (t1)"
    st = r.choice([0, 30, 50]) if name != "vmv_s_x" else 0
    I = lambda d, a, b: f"{r.choice(['vand.vv', 'vadd.vv', 'vmul.vv'])} v{d}, v{a}, v{b}"
    F = lambda d, a, b: f"{r.choice(['vfadd.vv', 'vfmul.vv', 'vfmin.vv', 'vfsgnj.vv', 'vfmax.vv'])} v{d}, v{a}, v{b}"
    L = r.choice([2, 4, 8]); g = r.sample(range(8, 32, L), 3) if L < 8 else [8, 16, 24]
    EL = f"li t0, {16 * L - r.choice([0, 0, r.randrange(16)])}\n vsetvli t0, t0, e16, m{L}, tu, mu"
    p = {"fpu_order": lambda: [EL, ld(g[0]), f"{r.choice(['vfadd.vv', 'vfmul.vv'])} v{g[1]}, v{g[0]}, v{g[0]}", f"{r.choice(['vfmax.vv', 'vfsgnj.vv'])} v{g[2]}, v{g[1]}, v{g[1]}"],
         "red_load": lambda: [EL, f"vmv.s.x v{v[0] % 8}, x0", ld(g[0]), f"vfredusum.vs v{v[1] % 8}, v{g[0]}, v{v[0] % 8}"],
         "store_mul": lambda: [EL, ld(g[0]), f"vfadd.vv v{g[1]}, v{g[0]}, v{g[2]}", ld(g[1], "s0", "s"), "mul t3, a0, a0\n add a0, a0, t3", f"vfadd.vv v{g[2]}, v{g[1]}, v{g[1]}", ld(g[2], "s0", "s")]}[name]()
    seed = r.randrange(1, 99)
    fuzz.PLUS = [f"+stall={st}", f"+verilator+seed+{seed}"]
    x = fuzz.run(p, fuzz.data(random.Random(1)), "s"); n += 1
    if x:
        print(name, "seed", s, x.split("\n")[0], fuzz.PLUS, p, flush=True); break
    if n > 250: print(name, "none", flush=True); break
