# Copyright 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Author: Luca Balboni, Fondazione Chips-IT
"""regs.py <OLD|NEW> <status|read_commit|read_clear|clear_state> [vcd]: directed tests of the control registers"""
import os
import subprocess
import sys
import tempfile

import numpy as np

import sweep

v, name = sys.argv[1:3]
extra = [f"+vcd={sys.argv[3]}"] if len(sys.argv) > 3 else []
d = tempfile.mkdtemp()
job = sweep.Job(0, 8, 16, 16)
job.build(np.random.default_rng(1), sweep.BASE)
sweep.write_hex(f"{d}/i.hex", job.buf, job.start, job.end)
load, run = f"I {d}/i.hex", job.config()
dump = f"D {d}/o.hex {job.start // 4:x} {job.end // 4 - 1:x}"
cmds = {
    # STATUS in the cycle after the trigger must say that the engine works
    "status": [load, *run, "R c", "R c", "R c", "Q 5000"],
    # A read of COMMIT_TRIGGER is no trigger: only one job runs
    "read_commit": [load, "Z", *run, "E 5000", "R 0", "N 300", "Q 5000"],
    # A read of SOFT_CLEAR does not stop the running job
    "read_clear": [load, *run, "N 40", "R 14", "E 5000", "N 20", dump],
    # Engine cleared alone in the middle of a job, then a new job
    "clear_state": [load, *run, "N 40", "W 14 1", "N 10", load, "F", *run, "E 5000", "N 20", dump],
}[name]
out = sweep.run(v, cmds, extra)
log = [l.split() for l in out.splitlines()]
reads = [l for l in log if l and l[0] == "R"]
if name == "status":
    bad = [r[2] for r in reads] != ["00000001"] * 3
elif name == "read_commit":
    bad = [l[-1] for l in log if l and l[0] == "Q"] != ["1"]
else:
    bad = "E timeout" in out or job.check(sweep.read_hex(f"{d}/o.hex", job.start, len(job.buf))) is not None
subprocess.run(["rm", "-r", d])
print("\n".join(l for l in out.splitlines() if l[:2] in ("R ", "Q ", "E ")))
print("FAIL" if bad else "PASS", name, v)
sys.exit(bad)
