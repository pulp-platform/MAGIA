# Author: Luca Balboni, Fondazione Chips-IT
"""directed.py <OLD|NEW> [vcd] [case]: one short program per bug, compared with the model; with vcd it writes waves/<case>_<OLD|NEW>.vcd"""
import os, sys
os.environ['ANY'] = '1'; os.environ['STEP'] = '1'
import fuzz, gen, iss
from gen import *
N, FCSR = 0x13, 3
elw = [0x20 << 12 | 16 << 7 | 0x37, I(0x0b, 5, 3, 16, 0x10)]
inc = [I(0x13, 6, 0, 6, 1)]
z = [I(0x13, 6, 0, 0, 0)]
CASES = {
    # name: units, extra plusargs, what a failure means
    'cr1_fflags_read_after_fp16': ([('raw', li(5, 0x3c00) + li(6, 0x0001) + [I(0x73, 0, 5, 0, 1), R(0x53, 7, 0, 5, 6, 2), I(0x73, 8, 2, 0, 1), N, N])], []),
    'cr1_fflags_write_after_fp16': ([('raw', li(5, 0x3c00) + li(6, 0x0001) + [R(0x53, 7, 0, 5, 6, 2), I(0x73, 0, 5, 0, 1), N, N])], []),
    'cr2_elw_ends_loop': ([('raw', z), ('loop', 'setupi', 0, 4, [inc, inc, elw])], ['+elw=0']),
    'cr2_elw_ends_outer_loop': ([('raw', z), ('nest', 'setup', 3, 2, [], [inc, inc, inc], [inc, inc, elw])], ['+elw=6']),
    'cr3_csr_ends_empty_loop': ([('raw', z), ('loop', 'setupi', 0, 0, [inc, inc, [I(0x73, 0, 5, 0, FCSR)]])], []),
    'cr4_step_csr_ends_loop': ([('raw', z), ('loop', 'setupi', 0, 4, [inc, inc, [I(0x73, 0, 5, 0, FCSR)]])], ['+halt_at=110']),
}
SEED = {'cr4_step_csr_ends_loop': 2}  # 40 single steps after the halt
v, vcd = sys.argv[1], 'vcd' in sys.argv[2:]; os.makedirs(fuzz.T, exist_ok=True); bad = 0
only = [a for a in sys.argv[2:] if a != 'vcd']
for n, (u, a) in CASES.items():
    if only and n not in only: continue
    m = gen.image(u, SEED.get(n, 3), True); s = iss.ISS(m); assert s.run(0x1000, 60000)
    # The halt has to fall inside the loop: try every cycle of it
    for h in (range(50, 130) if n.startswith('cr4') and 'HALT' not in os.environ else [int(os.environ.get('HALT', 110))]):
        b = [f'+halt_at={h}' if y.startswith('+halt_at') else y for y in a]
        x, o = fuzz.rtl(v + ('_vcd' if vcd else ''), m, ['+gnt=100', '+lat=1', '+timeout=6000', *b], n, [f'+vcd={fuzz.D}/waves/{n}_{v}.vcd'] if vcd else [])
        d = fuzz.diff(s, x)
        if d: break
    if n.startswith('cr4'): n += f' (halt_at={h})' if d else ''
    bad += bool(d)
    print(v, n, 'FAIL ' + ', '.join(d[:4]) if d else 'pass', next((l for l in o.splitlines() if 'cycles' in l), ''))
sys.exit(bad != 0)
