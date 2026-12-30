#!/bin/bash
# build.sh <OLD|NEW|RMx>: verilate the MAGIA RedMulE wrapper, WAVES=1 builds obj_<V>_vcd that takes +vcd=<file>
cd $(dirname $0); V=$1; . ./files.sh $V $PWD/files_$V.f
P="_pkg\.sv$|_package\.sv$|riscv_instr\.sv$|/defs_"
# Packages first, the modules are found by name
grep -E "^\+" files_$V.f > f_$V.f
grep -E "^/" files_$V.f | grep -E "$P" | grep -v "_tb\.\|_test" >> f_$V.f
grep -E "^/" files_$V.f | grep -vE "$P" | sed 's/^/-v /' >> f_$V.f
O=obj_$V; [ -n "$WAVES" ] && O=obj_${V}_vcd EXTRA="--trace-vcd --trace-structs"
verilator --binary --timing --top-module tb --Mdir $O -j ${SLURM_CPUS_PER_TASK:-1} -O3 --x-initial fast -Wno-fatal -Wno-lint -Wno-style \
  -Wno-UNOPTFLAT -Wno-BLKANDNBLK -Wno-MULTIDRIVEN -Wno-ENUMVALUE $EXTRA -f f_$V.f tb.sv > build_$O.log 2>&1 || { grep -m12 "%Error" build_$O.log; exit 1; }
