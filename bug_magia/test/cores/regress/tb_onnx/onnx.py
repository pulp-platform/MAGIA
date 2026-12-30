"""onnx.py <OLD|NEW|MODEL> [test...]: the Spatz task of an ONNX test of the SDK, with its data, on Spatz alone.

The result is compared with the reference of the test as the SDK does (100 ULP). MODEL computes the same
operations with numpy half precision (gemm, hardsigmoid, hardswish)."""
import os
import re
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SDK = os.environ["SDK"]
TB = HERE + "/../tb_spatz"
WORK = os.environ.get("TMPDIR", "/tmp") + "/onnx"
os.makedirs(WORK, exist_ok=True)
RES, N = 0x20002000, 4096
#        parameters of the task, elements to use
TESTS = {
    # transA and transB share a word
    "gemm": (["ALPHA", "BETA", "A", "B", "C", "RES", 0, 0, 64, 64, 64], 4096),
    "groupnorm": (["gamma_vec", "beta_vec", "input_vec", "RES", 0, "epsilon", 16, 2048], 2048),
    "hardsigmoid": (["X", "RES", 0, "alpha", "beta", 0, N, N], N),
    "hardswish": (["X", "RES", 0, 0, N, N], N),
    "instancenorm": (["gamma", "beta", "input_vec", "RES", 0, "epsilon", 2048], 2048),
    "layernorm": (["gamma_vec", "beta_vec", "input_vec", "RES", 0, "epsilon", 2048], 2048),
}


def load(test):
    s = re.sub(r"/\*.*?\*/|//[^\n]*", "", open(f"{SDK}/tests/spatz_on_magia/onnx_{test}/test_data/data.h").read(), flags=re.S)
    return {m[1]: np.array([float(x.strip().rstrip("f")) for x in m[2].strip("{} \n,").split(",") if x.strip()], np.float16)
            for m in re.finditer(r"float16 (\w+)(?:\[\])?\s*=\s*([^;]*);", s)}


def ordered(x):
    x = np.asarray(x, np.float16).view(np.uint16).astype(int)
    return np.where(x & 0x8000, 0x8000 - (x & 0x7FFF), x + 0x8000)


def report(who, test, got, exp):
    ulp = abs(ordered(got) - ordered(exp))
    bad = np.flatnonzero((ulp > 100) | ~np.isfinite(got))
    first = f", first {bad[0]}: expected {exp[bad[0]]!s} got {got[bad[0]]!s}, largest absolute error {abs(got.astype(float) - exp.astype(float))[bad].max():.2e}" if len(bad) else ""
    print(f"{who} {test:13} {len(bad)} of {len(got)} elements over 100 ULP{first}", flush=True)
    return len(bad)


def model(test, d):
    h = np.float16
    if test == "hardsigmoid":
        return np.maximum(np.minimum(d["X"] * d["alpha"] + d["beta"], h(1)), h(0))
    if test == "hardswish":
        return np.maximum(np.minimum(d["X"] * h(1 / 6) + h(0.5), h(1)), h(0)) * d["X"]
    if test == "gemm":
        A, B, C = (d[k][:4096].reshape(64, 64).astype(float) for k in "ABC")
        acc = np.zeros((64, 64), h)
        for k in range(64):
            acc = (A[:, k:k + 1] * B[k] + acc).astype(h)  # vfmacc.vf: a product of two halves is exact, one rounding
        acc = (acc.astype(float) * float(d["ALPHA"][0])).astype(h)
        return (float(d["BETA"][0]) * C + acc).astype(h).ravel()
    return None


def rtl(who, test, d):
    par, n = TESTS[test]
    mem = np.zeros(0x20000, np.uint16)
    addr, words = 0x20004000, []
    for p in par:
        if p == "RES": p = RES
        elif isinstance(p, str):
            v = d[p].view(np.uint16)[:4096]
            mem[(addr - 0x20000000) // 2:][:len(v)] = v
            p, addr = addr, addr + 0x4000
        words.append(p)
    mem.view(np.uint32)[0x200 // 4:][:len(words)] = words
    mem.view(np.uint32)[0x100 // 4] = 0x20000200
    b = f"{WORK}/{test}"
    open(b + ".l1", "w").write("\n".join("%08x" % x for x in mem.view(np.uint32)) + "\n")
    task = f"{SDK}/tests/spatz_on_magia/onnx_{test}"
    open(b + ".c", "w").write(f'#include "{task}/spatz_task/onnx_{test}_task.c"\nint main(void) {{ onnx_{test}_task(); __asm__ volatile("fence"); for (volatile int i = 0; i < 300; i++); *(volatile uint32_t *)0x20000000 = 1; for (;;); }}\n')
    fence = [x for f in ("fpu", "vld", "vst") for x in (f"-DSPATZ_{f.upper()}_FENCE_EN={os.environ.get('FENCE', '1')}", "-include", f"{SDK}/targets/magia/include/utils/spatz_{f}_fence.h")]
    subprocess.run(["clang", "--target=riscv32-unknown-elf", "-mcpu=generic-rv32", "-march=rv32imafzfh_zve32f_zvfh_zvl256b", "-menable-experimental-extensions",
                    "-mabi=ilp32f", "-O2", "-w", "-fno-vectorize", "-fno-slp-vectorize", "-nostdlib", "-ffreestanding", "-fno-builtin", "-fuse-ld=lld", "-ffixed-x4", *fence,
                    f"-I{HERE}/stub", f"-I{task}/include", f"-I{SDK}/targets/magia/include", "-T", TB + "/link.ld", TB + "/crt.S", b + ".c", "-o", b + ".elf"], check=True)
    subprocess.run(["llvm-objcopy", "-O", "binary", "-j", ".text", "-j", ".rodata", b + ".elf", b + ".bin"], check=True)
    code = open(b + ".bin", "rb").read()
    code += b"\0" * (-len(code) % 4)
    open(b + ".hex", "w").write("\n".join("%08x" % x for x in np.frombuffer(code, np.uint32)) + "\n")
    r = subprocess.run([f"{TB}/obj_{who}/Vtb", f"+hex={b}.hex", f"+l1hex={b}.l1", f"+dump={b}.out", "+timeout=2000000"] + os.environ.get("PLUS", "").split(), capture_output=True, text=True)
    if "DONE" not in r.stdout:
        print(who, test, "no end:", r.stdout[-300:].replace("\n", " "))
        return None
    print(" ", " ".join(x for x in r.stdout.split("\n") if "DONE" in x))
    out = np.array([int(x, 16) for x in open(b + ".out").read().split() if not x.startswith(("//", "@"))], np.uint32)
    return out[0x1000 // 4:].view(np.float16)[:n]


who, bad = sys.argv[1], 0
for test in sys.argv[2:] or TESTS:
    d = load(test)
    exp = next(d[k] for k in ("G", "expected_vec") if k in d)
    if who == "MODEL":
        got = model(test, d)
        if got is not None: report(who, test, got, exp)
        continue
    got = rtl(who, test, d)
    bad += 1 if got is None else report(who, test, got, exp[:len(got)]) > 0
sys.exit(bad != 0)
