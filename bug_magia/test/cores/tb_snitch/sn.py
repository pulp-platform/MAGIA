# Author: Luca Balboni, Fondazione Chips-IT
"""sn.py <OLD|NEW> <first seed> <programs> [on=class,...] [n=] [irq=1] [max=]: random scalar programs with a few vector accesses, RTL against Spike

Memory (all in L1): s0 = small area that everything uses, 0x20002000 = results. With irq=1 a transparent handler runs at random points."""
import os, random, struct, subprocess, sys
from multiprocessing import Pool
D = os.path.dirname(os.path.abspath(__file__)); T = os.environ.get('TMPDIR', '/tmp') + '/snf'
G = ['a0', 'a1', 'a2', 'a3', 'a4', 'a5', 't3', 't4']; F = ['fa0', 'fa1', 'fa2', 'fa3', 'fa4']; V = ['v1', 'v2', 'v3']
CL = ('alu', 'mul', 'lw', 'sw', 'lb', 'sb', 'amo', 'lrsc', 'flw', 'fsw', 'flh', 'fsh', 'fp', 'fph', 'fx', 'csr', 'vle', 'vse', 'vop', 'fence', 'br', 'exc')
HEAD = """
    .section .text.start, "ax"
    .globl _start
_start:
    la t0, trap
    csrw mtvec, t0
    li t0, 0x6600
    csrs mstatus, t0
    li sp, 0x20003800
    li s0, 0x20001000
    li s1, 0x20002800
    li s2, 0x20002000
    vsetivli t0, 4, e32, m1, ta, ma
    vle32.v v1, (s0)
    vle32.v v2, (s0)
    vle32.v v3, (s0)
"""
TAIL = """
    csrr t0, fcsr
    csrw mie, x0
    fence
    sw t0, 128(s2)
    csrr t0, mscratch
    sw t0, 132(s2)
    sw s1, 136(s2)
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
    addi sp, sp, -16
    sw t0, 0(sp)
    sw t1, 4(sp)
    csrr t0, mcause
    bltz t0, irq
    csrr t1, mepc
    sw t1, 0(s1)
    sw t0, 4(s1)
    addi s1, s1, 8
    addi t1, t1, 4
    csrw mepc, t1
    lw t1, 4(sp)
    lw t0, 0(sp)
    addi sp, sp, 16
    mret
irq:
    li t0, 0x00300008
    sw x0, 0(t0)
    fence
    lw t0, 0(t0)
    lw t1, 4(sp)
    lw t0, 0(sp)
    addi sp, sp, 16
    mret
    .section .data
    .globl tohost, fromhost, begin_signature, end_signature
tohost:   .word 0, 0
fromhost: .word 0, 0
    .balign 4096
begin_signature:
"""


class Gen:
    def __init__(s, seed, o):
        s.r = r = random.Random(seed); s.lab = 0; s.irq = 'irq' in o
        c = o['on'].split(',') if 'on' in o else [k for k in CL if r.random() < .5] or ['alu']
        for k in o.get('off', '').split(','):
            if k in c: c.remove(k)
        s.w = {k: r.choice([1, 2, 5]) for k in c}; s.w.setdefault('alu', 1); s.span = r.choice([4, 8, 16])
        for k in ('exc', 'fence'):
            if k in s.w: s.w[k] = .5

    def a(s, sz=4): return s.r.randrange(0, 4 * s.span, sz)

    def one(s, k=None):
        r = s.r; g = lambda: r.choice(G); f = lambda: r.choice(F); v = lambda: r.choice(V)
        k = k or r.choices(list(s.w), list(s.w.values()))[0]
        if k == 'alu':
            if r.random() < .5: return f"{r.choice(['add', 'sub', 'xor', 'sltu', 'slt', 'sll', 'sra', 'and'])} {g()}, {g()}, {g()}"
            return f"{r.choice(['addi', 'xori', 'sltiu', 'andi'])} {g()}, {g()}, {r.randrange(-99, 99)}"
        if k == 'mul': return f"{r.choice(['mul', 'mulh', 'mulhu', 'div', 'remu', 'rem', 'divu'])} {g()}, {g()}, {g()}"
        if k == 'lw': return f"lw {g()}, {s.a()}(s0)"
        if k == 'sw': return f"sw {g()}, {s.a()}(s0)"
        if k == 'lb': return r.choice([f"lb{r.choice(['', 'u'])} {g()}, {s.a(1)}(s0)", f"lh{r.choice(['', 'u'])} {g()}, {s.a(2)}(s0)"])
        if k == 'sb': return r.choice([f"sb {g()}, {s.a(1)}(s0)", f"sh {g()}, {s.a(2)}(s0)"])
        if k == 'amo': return f"addi t0, s0, {s.a()}\n amo{r.choice(['add', 'swap', 'xor', 'or', 'and', 'min', 'maxu', 'max', 'minu'])}.w {g()}, {g()}, (t0)"
        if k == 'lrsc': return f"addi t0, s0, {s.a()}\n lr.w {g()}, (t0)\n sc.w {g()}, {g()}, (t0)"
        if k == 'flw': return f"flw {f()}, {s.a()}(s0)"
        if k == 'fsw': return f"fsw {f()}, {s.a()}(s0)"
        if k == 'flh': return f"flh {f()}, {s.a(2)}(s0)"
        if k == 'fsh': return f"fsh {f()}, {s.a(2)}(s0)"
        if k == 'fp': return r.choice([f"{r.choice(['fadd', 'fsub', 'fmul'])}.s {f()}, {f()}, {f()}", f"{r.choice(['fsgnj', 'fsgnjx', 'fmin', 'fmax'])}.s {f()}, {f()}, {f()}", f"fmadd.s {f()}, {f()}, {f()}, {f()}"])
        if k == 'fph': return r.choice([f"{r.choice(['fadd', 'fsub', 'fmul'])}.h {f()}, {f()}, {f()}", f"{r.choice(['fsgnj', 'fsgnjx', 'fmin', 'fmax'])}.h {f()}, {f()}, {f()}"])
        if k == 'fx': return r.choice([f"{r.choice(['feq', 'flt', 'fle'])}.s {g()}, {f()}, {f()}", f"fmv.x.w {g()}, {f()}", f"fmv.w.x {f()}, {g()}", f"fcvt.s.w {f()}, {g()}", f"fclass.s {g()}, {f()}"])
        if k == 'csr':
            c = r.choice(['fflags', 'fflags', 'frm', 'fcsr', 'mscratch', 'mscratch'])
            if c == 'mscratch': return f"{r.choice(['csrrw', 'csrrs', 'csrrc'])} {g()}, {c}, {g()}"
            if c == 'frm': return f"csrrwi {g()}, {c}, {r.randrange(5)}"
            if c == 'fcsr': return r.choice([f"csrrw {g()}, {c}, x0", f"csrr {g()}, {c}"])
            x = g(); return r.choice([f"csrrwi {x}, {c}, {r.randrange(32)}", f"csrr {x}, {c}", f"csrrw {x}, {c}, {r.choice([x, g()])}", f"csrrci {x}, {c}, {r.randrange(32)}"])
        if k == 'vle': return f"addi t0, s0, {s.a()}\n vle32.v {v()}, (t0)"
        if k == 'vse': return f"addi t0, s0, {s.a()}\n vse32.v {v()}, (t0)"
        if k == 'vop': return f"vadd.vv {v()}, {v()}, {v()}"
        if k == 'fence': return 'fence'
        if k == 'br':
            s.lab += 1; b = [s.one(r.choice([q for q in s.w if q != 'br'])) for _ in range(r.randrange(1, 4))]
            return f"{r.choice(['beq', 'bne', 'bltu', 'bge'])} {g()}, {g()}, 7f\n " + '\n '.join(b) + '\n7:'
        if k == 'exc': return r.choice(['ecall', f"lw {g()}, {s.a() | 2}(s0)", f"sh {g()}, {s.a() | 1}(s0)", '.word 0xffffffff'])

    def program(s, n):
        i = [f"li {x}, {s.r.choice([0, 1, -1, s.r.getrandbits(32) - 2**31])}" for x in G] + [f"flw {x}, {4*i}(s0)" for i, x in enumerate(F)]
        return ['\n '.join(i + (["li t0, 0x800\n csrs mie, t0\n li t0, 8\n csrs mstatus, t0"] if s.irq else []))] + [s.one() for _ in range(n)] + \
               ["csrci mstatus, 8\n fence\n " + '\n '.join([f"sw {x}, {4*i}(s2)" for i, x in enumerate(G)] + [f"fsw {x}, {32 + 4*i}(s2)" for i, x in enumerate(F)] + [f"addi t0, s2, {64 + 16*i}\n vse32.v {x}, (t0)" for i, x in enumerate(V)])]


def data(r):
    return [r.choice([0, 0x3f800000, 0x40000000, 0xbf800000, 0x3c003c00, 0x40400000, 0x4048f5c3, 0x3eaaaaab, 0xffffbc00, 1, 0x80000000, r.getrandbits(32)]) for _ in range(256)] + [0] * 3072


def run(v, prog, dat, tag, plus):
    b = f'{T}/{tag}'
    with open(b + '.S', 'w') as f: f.write(HEAD + '\n'.join(' ' + x for x in prog) + TAIL + '\n'.join('    .word 0x%08x' % x for x in dat) + '\nend_signature:\n')
    r = subprocess.run(['clang', '--target=riscv32-unknown-elf', '-march=rv32imafzfh_zve32f_zvfh_zvl256b', '-mabi=ilp32f', '-nostdlib', '-fuse-ld=lld', f'-Wl,-T,{D}/fuzz.ld', b + '.S', '-o', b + '.elf'], capture_output=True, text=True)
    if r.returncode: return 'ASM ' + r.stderr[:300]
    for sec, out in (('.text', '.hex'), ('.data', '.l1')):
        subprocess.run(['llvm-objcopy', '-O', 'binary', '-j', sec, b + '.elf', b + '.bin'], check=True)
        x = open(b + '.bin', 'rb').read(); x += b'\0' * (-len(x) % 4)
        open(b + out, 'w').write('\n'.join('%08x' % y for y, in struct.iter_unpack('<I', x)) + '\n')
    subprocess.run([D + '/bin/spike', '--isa=rv32gcv_zfh', '--varch=vlen:256,elen:32', '-m0x20000000:0x100000,0x8c000000:0x100000,0x300000:0x1000', '--pc=0x8c000000', f'+signature={b}.sig', '+signature-granularity=4', b + '.elf'], capture_output=True, timeout=60)
    ref = [int(x, 16) for x in open(b + '.sig').read().split()]
    o = subprocess.run([f'{D}/obj_{v}/Vtb', f'+hex={b}.hex', f'+l1hex={b}.l1', f'+dump={b}.out', '+timeout=60000'] + plus, capture_output=True, text=True, cwd=T).stdout
    if 'DONE' not in o: return 'HANG ' + o[o.find('TIMEOUT'):][:24].strip()
    got = [int(x, 16) for x in open(b + '.out').read().split() if not x.startswith(('//', '@'))]
    bad = [i for i, (x, y) in enumerate(zip(got, ref)) if x != y and i < 0x2700 // 4]
    return 'DIFF ' + ', '.join('%x: rtl %08x spike %08x' % (0x1000 + 4*i, got[i], ref[i]) for i in bad[:3]) if bad else None


def one(a):
    v, seed, o = a; r = random.Random(seed ^ 0x55); g = Gen(seed, o); p = g.program(int(o.get('n', 40))); dat = data(r)
    plus = [f'+stall={r.choice([0, 0, 30, 60])}', f'+obi_lat={r.choice([1, 5])}', f'+verilator+seed+{seed + 1}'] + ([f'+irq_every={r.choice([60, 150, 400])}'] if 'irq' in o else [])
    x = run(v, p, dat, f'{v}{seed}', plus)
    if x and not x.startswith('ASM') and 'noshrink' not in o:
        ch = True
        while ch:
            ch = False
            for k in (8, 4, 2, 1):
                i = 1
                while i < len(p) - 1:
                    q = p[:i] + p[min(i + k, len(p) - 1):]; y = run(v, q, dat, f'{v}{seed}', plus)
                    if y and y[:4] == x[:4]: p, ch = q, True
                    else: i += k
        x = run(v, p, dat, f'{v}{seed}', plus)
    return seed, x, p, plus


if __name__ == '__main__':
    os.makedirs(T, exist_ok=True); v, s0, n = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]); o = dict(x.split('=', 1) for x in sys.argv[4:]); bad = 0
    with Pool(int(os.environ.get('SLURM_CPUS_PER_TASK', 1))) as po:
        for seed, x, p, plus in po.imap_unordered(one, [(v, s, o) for s in range(s0, s0 + n)]):
            if x:
                bad += 1; print('seed', seed, x, ' '.join(plus)); print('\n'.join('     ' + y.replace('\n', ';') for y in p[1:-1]), flush=True)
                if bad >= int(o.get('max', 4)): po.terminate(); break
    print(f'{v}: {bad} of {n} programs fail', ' '.join(sys.argv[4:])); sys.exit(bad != 0)
