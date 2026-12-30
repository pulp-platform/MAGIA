# Copyright 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Author: Luca Balboni, Fondazione Chips-IT
"""vcdq.py <vcd> <from ns> <to ns> <path regex>...: changes of the signals in a time window, or -l to list the paths."""
import re
import sys

path, t0, t1 = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
pats, scope, ids, unit = [re.compile(p) for p in sys.argv[4:] if p != "-l"], [], {}, 1e-3
now, val, shown = 0.0, {}, False
with open(path) as f:
    for line in f:
        t = line.split()
        if not t:
            continue
        if t[0] == "$timescale":
            unit = {"1ps": 1e-3, "1ns": 1.0}[t[1]]
        elif t[0] == "$scope":
            scope.append(t[2])
        elif t[0] == "$upscope":
            scope.pop()
        elif t[0] == "$var":
            n = ".".join(scope + [t[4]]).removeprefix("$rootio.").removeprefix("TOP.")
            if any(p.search(n) for p in pats):
                ids.setdefault(t[3], []).append(n)
        elif t[0] == "$enddefinitions":
            if "-l" in sys.argv:
                print("\n".join(sorted(n for v in ids.values() for n in v)))
                sys.exit()
        elif line[0] == "#":
            now = int(line[1:]) * unit
            if now >= t0 and not shown:
                shown = True
                for i, v in val.items():
                    print(f"{t0:10.1f}* {ids[i][0]} = {v}")
            if now > t1:
                break
        elif line[0] in "01xzb":
            v, i = (t[0][1:], t[1]) if line[0] == "b" else (line[0], line[1:].strip())
            if i in ids:
                v = f"{int(v, 2):x}" if set(v) <= {"0", "1"} else v
                val[i] = v
                if now >= t0:
                    print(f"{now:10.1f}  {ids[i][0]} = {v}")
