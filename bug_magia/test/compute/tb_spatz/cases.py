"""cases.py <OLD|NEW> [name...]: one short program per bug of the vector unit, the final registers and memory are compared with Spike."""
import random
import sys

sys.argv, names = sys.argv[:2] + ["1", "1"], sys.argv[2:]  # fuzz reads its own arguments
import fuzz

E16 = "li t0, 16\n vsetvli t0, t0, e16, m1, tu, mu"


def ld(r, off, base="s0", tail=""):
    return f"li t1, {off}\n add t1, {base}, t1\n vle16.v v{r}, (t1){tail}"


def st(r, off, tail=""):
    return f"li t1, {off}\n add t1, s0, t1\n vse16.v v{r}, (t1){tail}"


CASES = {
    # name: (program, stall percentages to try)
    "widen_tail": ([E16.replace("16\n", "7\n", 1), "vwadd.vv v8, v4, v16", "vwmul.vv v10, v4, v16"], [0]),
    "widen_special": ([E16, ld(4, 1024, "s1"), ld(6, 1100, "s1"), "vfwadd.vv v8, v4, v6", "vfwmul.vv v10, v4, v6"], [0]),
    "fpu_to_ipu": ([E16.replace("16\n", "7\n", 1), "vfmsac.vv v4, v8, v12", "vmv.x.s t3, v16\n add a0, a0, t3", "vfnmsac.vv v20, v8, v12", "vadd.vv v24, v8, v12"], [0]),
    "fpu_order": (["li t0, 32\n vsetvli t0, t0, e16, m2, tu, mu", ld(14, 1596, "s1"), "vfadd.vv v24, v14, v14", "vfmax.vv v28, v24, v24"], [0, 30, 50]),
    "cmp_next": ([E16, "vmfle.vv v0, v4, v8", "vfadd.vv v12, v16, v20", "vfadd.vv v13, v16, v20"], [0]),
    "red_load": (["li t0, 128\n vsetvli t0, t0, e16, m8, tu, mu", "vmv.s.x v1, x0", ld(8, 348, "s1"), "vfredusum.vs v4, v8, v1"], [0, 30, 50]),
    "red_ipu": ([E16, "vadd.vv v4, v8, v12", "vredsum.vs v16, v20, v24", "vredmax.vs v17, v20, v24"], [0]),
    "war": ([E16, "vadd.vv v12, v20, v4", "vmv.v.v v20, v20", "vadd.vv v20, v8, v8", "vadd.vv v8, v16, v16"], [0, 30]),
    "lmul_raw": (["li t0, 64\n vsetvli t0, t0, e32, m8, tu, mu", "vle32.v v24, (s0)", E16, "vadd.vv v28, v20, v30"], [0, 30]),
    "vl0": ([E16, "vsetivli x0, 0, e16, m1, tu, mu", "vadd.vv v4, v8, v12", "vle16.v v16, (s0)", E16], [0]),
    "store_rsp": ([E16, "vand.vv v31, v7, v1", "vadd.vv v31, v7, v17", ld(31, 954, "s1"), st(24, 1450)], [0]),
    "masked_load": ([E16, ld(16, 1104, "s1"), ld(24, 872, "s1", ", v0.t"), st(24, 702)], [0]),
    "masked_store": (["li t0, 64\n vsetvli t0, t0, e16, m4, tu, mu", st(4, 256, ", v0.t"), st(8, 512, ", v0.t")], [0, 30, 50, 70]),
    "store_store": (["li t0, 20\n vsetvli t0, t0, e8, m1, tu, mu"] + [f"li t1, {o}\n add t1, s0, t1\n vse8.v v{v}, (t1)" for v, o in ((4, 256), (5, 320), (6, 386), (7, 512), (8, 578), (9, 640))], [0, 30, 50, 70]),
    "vmv_s_x": ([E16, "vadd.vv v31, v28, v18", "vmv.s.x v28, a0", "vmv.s.x v16, a0"], [0]),
    "slide_waw": (["li t0, 10\n vsetvli t0, t0, e16, m1, tu, mu", "vslideup.vi v16, v24, 7", "vmax.vv v16, v16, v20", "li t2, 3\n vslide1down.vx v24, v20, t2", "li t2, 18\n vslide1down.vx v12, v24, t2", ld(12, 310)], [0, 40]),
    "index_word": (["li t0, 64\n vsetvli t0, t0, e16, m4, tu, mu", "li t1, 0x20003600\n vle16.v v16, (t1)", "vluxei16.v v4, (s0), v16"], [0, 40]),
    "narrow_mask": (["li t0, 5\n vsetvli t0, t0, e8, m1, tu, mu", "vfncvt.x.f.w v8, v16, v0.t"], [0]),
    "slideup": ([E16, "vslideup.vi v28, v16, 20"], [0]),
}
if __name__ == "__main__":
    bad = 0
    for name in names or CASES:
        prog, stalls = CASES[name]
        res = None
        for stall in stalls:
            for seed in range(1, 13 if stall else 2):
                fuzz.PLUS = [f"+stall={stall}", f"+verilator+seed+{seed}"]
                res = res or fuzz.run(prog, fuzz.data(random.Random(seed)), f"case_{name}")
        bad += bool(res)
        print(f"{fuzz.VARIANT} {name:14} {'FAIL ' + res if res else 'pass'}", flush=True)
    sys.exit(bad != 0)
