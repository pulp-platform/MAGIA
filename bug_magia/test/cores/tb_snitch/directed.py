# Author: Luca Balboni, Fondazione Chips-IT
"""directed.py <OLD|NEW> [vcd] [case...]: one short program per bug, compared with Spike; with vcd it writes waves/<case>_<OLD|NEW>.vcd"""
import os, subprocess, struct, sys
import sn
INIT = '\n '.join(['li a0, 0x11111111', 'li a1, 0x3f800000', 'li a2, 1', 'li a3, -1', 'li a4, 0', 'li a5, 0', 'li t3, 0', 'li t4, 0',
                   'flw fa0, 32(s0)', 'flw fa1, 36(s0)', 'flw fa2, 40(s0)', 'flw fa3, 44(s0)', 'flw fa4, 48(s0)', 'fence'] + ['nop'] * 40)
END = 'csrci mstatus, 8\n fence\n ' + '\n '.join(['nop'] * 40 + [f"sw {x}, {4*i}(s2)" for i, x in enumerate(sn.G)] + [f"fsw {x}, {32 + 4*i}(s2)" for i, x in enumerate(sn.F)] +
                              [f"addi t0, s2, {64 + 16*i}\n vse32.v {x}, (t0)" for i, x in enumerate(sn.V)])
DAT = [0xa0000000 + i for i in range(8)] + [0x3f800000, 0x3eaaaaab, 0x40400000, 0x4048f5c3, 1] + [0xb0000000 + i for i in range(1011 + 2048)] + [0] * 13
S = ['+stall=60', '+obi_lat=5']; Q = ['+stall=0', '+obi_lat=5']
R = 'addi t0, s0, 0\n '
CASES = {  # name: program, plusargs, number of memory seeds to try
    'sn1_sw_vle':      (R + 'sw a0, 0(s0)\n sw a0, 4(s0)\n vle32.v v1, (t0)', S, 40),
    'sn1_fsw_vle':     (R + 'fsw fa0, 0(s0)\n fsw fa1, 4(s0)\n vle32.v v1, (t0)', S, 40),
    'sn1_flw_vse':     (R + 'flw fa0, 0(s0)\n flw fa1, 4(s0)\n flw fa2, 8(s0)\n flw fa3, 12(s0)\n flw fa4, 16(s0)\n addi t0, s0, 12\n vse32.v v3, (t0)', Q, 1),
    'sn1_lw_fsw':      ('fsw fa1, 4(s0)\n flh fa0, 14(s0)\n lw t4, 0(s0)\n fsw fa2, 0(s0)', S, 40),
    'sn1_amo_vle':     (R + 'amoadd.w a4, a2, (t0)\n vle32.v v1, (t0)', Q, 1),
    'sn2_csrrw_wait':  ('li a4, 21\n fmadd.s fa2, fa0, fa1, fa2\n csrrw a4, fflags, a4\n csrr a5, fflags', Q, 1),
    'sn4_div':         ('div a4, a3, a2\n rem a5, a3, a2', Q, 1),
    'sn3_double_amo':  ('li t0, 0x800\n csrs mie, t0\n csrsi mstatus, 8\n addi t0, s0, 0\n' + ' amoadd.w a4, a2, (t0)\n add a5, a5, a4\n' * 40, Q + ['+irq_every=60'], 1),
    'sn5_fmv_x_w':     ('li a5, 1\n fclass.s a1, fa1\n fcvt.s.w fa1, a5\n flt.s a1, fa3, fa1\n fmadd.s fa4, fa1, fa0, fa0\n fmv.x.w a1, fa2\n and a3, a2, a2', Q, 1),
    'sn8_fflags':      ('fadd.s fa2, fa0, fa1\n csrrw a4, fcsr, x0', Q, 1),
}


def crt(v, vcd):
    """Lost interrupt: sweep of the distance of the next request, 6 tasks must run"""
    b = f'{sn.T}/crt_{v}'
    subprocess.run(['clang', '--target=riscv32-unknown-elf', '-march=rv32imafzfh_zve32f_zvfh_zvl256b', '-mabi=ilp32f', '-nostdlib', '-fuse-ld=lld', f'-Wl,-T,{sn.D}/fuzz.ld', sn.D + '/crt.S', '-o', b + '.elf'], check=True)
    subprocess.run(['llvm-objcopy', '-O', 'binary', '-j', '.text', b + '.elf', b + '.bin'], check=True)
    x = open(b + '.bin', 'rb').read(); open(b + '.hex', 'w').write('\n'.join('%08x' % y for y, in struct.iter_unpack('<I', x + b'\0' * (-len(x) % 4))) + '\n')
    lost = []
    for lat in (5, 12, 20):
        for d in range(0, 60):
            p = [f'+hex={b}.hex', f'+irq_delay={d}', f'+obi_lat={lat}', '+timeout=6000']
            o = subprocess.run([f'{sn.D}/obj_{v}/Vtb', *p], capture_output=True, text=True, cwd=sn.T).stdout
            if 'EXIT 0' not in o: lost.append((lat, d))
    if vcd:
        lat, d = 12, FIRST
        subprocess.run([f'{sn.D}/obj_{v}_vcd/Vtb', f'+hex={b}.hex', f'+irq_delay={d}', f'+obi_lat={lat}', '+timeout=3000', f'+vcd={sn.D}/waves/sn3_lost_irq_{v}.vcd'], capture_output=True, cwd=sn.T)
    return f'FAIL, tasks lost for (obi_lat, irq_delay) {lost[:6]}, {len(lost)} of 180' if lost else None


def order(v, vcd):
    """FENCE after a vector load: the load of another port must not start before the vector load has finished"""
    p = R + "li t1, 0x00300040\n vle32.v v1, (t0)\n fence\n lw a4, 0(t1)"
    b = f'{sn.T}/sn6_{v}'; bad = []
    for s in range(1, 41):
        sn.run(v, [INIT, p, END], DAT, f'sn6_{v}', S)
        a = [f'+hex={b}.hex', f'+l1hex={b}.l1', '+timeout=6000', *S, f'+verilator+seed+{s}']
        o = subprocess.run([f'{sn.D}/obj_{v}/Vtb', *a, '+trace'], capture_output=True, text=True, cwd=sn.T).stdout.splitlines()
        lw = next(int(l.split()[0]) for l in o if 'OBI we 0 00300040' in l)
        vle = max(int(l.split()[0]) for l in o if l.split()[1:2] and l.split()[1] in ('H0', 'H1', 'H2', 'H3') and l.split()[2] == 'R' and int(l.split()[0]) < lw + 30 and '0000100' in l)
        if lw <= vle: bad.append((s, lw, vle))
        if vcd and (bad or v == 'NEW'):
            subprocess.run([f'{sn.D}/obj_{v}_vcd/Vtb', *a, f'+vcd={sn.D}/waves/sn6_fence_{v}.vcd'], capture_output=True, cwd=sn.T); break
    return f'FAIL, (seed, cycle of the lw request, cycle of the last vle request) {bad[:3]}, {len(bad)} of 40' if bad else None


FIRST = int(os.environ.get('IRQ_DELAY', 2))
v = sys.argv[1]; vcd = 'vcd' in sys.argv[2:]; only = [a for a in sys.argv[2:] if a != 'vcd']; bad = 0; os.makedirs(sn.T, exist_ok=True)
for n, (p, plus, k) in CASES.items():
    if only and n not in only: continue
    x = None
    for s in range(1, k + 1):
        x = sn.run(v, [INIT, p, END], DAT, f'{n}_{v}', plus + [f'+verilator+seed+{s}'])
        if x: break
    bad += bool(x); print(v, n, f'seed {s} {x}' if x else 'pass', flush=True)
    if vcd:
        s = int(os.environ.get('SEED', s if x else 1)); b = f'{sn.T}/{n}_{v}'
        subprocess.run([f'{sn.D}/obj_{v}_vcd/Vtb', f'+hex={b}.hex', f'+l1hex={b}.l1', '+timeout=6000', *plus, f'+verilator+seed+{s}', f'+vcd={sn.D}/waves/{n}_{v}.vcd'], capture_output=True, cwd=sn.T)
if not only or 'sn3_lost_irq' in only:
    x = crt(v, vcd); bad += bool(x); print(v, 'sn3_lost_irq', x or 'pass')
if not only or 'sn6_fence' in only:
    x = order(v, vcd); bad += bool(x); print(v, 'sn6_fence', x or 'pass')
sys.exit(bad != 0)
