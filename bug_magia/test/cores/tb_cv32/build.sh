#!/bin/bash
# build.sh <OLD|NEW>: verilate the core, WAVES=1 builds obj_<V>_vcd that takes +vcd=<file>
cd $(dirname $0); V=$1; . ../files.sh $V $PWD/files_$V.f
grep -E "^\+" files_$V.f > f_$V.f
grep -E "^/" files_$V.f | grep -E "_pkg\.sv$|_package\.sv$|/defs_" | grep -E "cv32e40px|fpnew|cf_math|common_cells|div_sqrt" | grep -v "_tb\.\|_test" >> f_$V.f
grep -E "^/" files_$V.f | grep -E "cv32e40px|fpnew|common_cells|div_sqrt|tech_cells" | grep -vE "_pkg\.sv$|_package\.sv$|/defs_" | while read f; do echo "-v $f"; done >> f_$V.f
O=obj_$V; [ -n "$WAVES" ] && O=obj_${V}_vcd EXTRA="--trace-vcd --trace-structs"
verilator --binary --timing --top-module tb --Mdir $O -j ${SLURM_CPUS_PER_TASK:-1} -O3 --x-initial fast -Wno-fatal -Wno-lint -Wno-style \
  -Wno-UNOPTFLAT -Wno-BLKANDNBLK -Wno-MULTIDRIVEN $EXTRA -f f_$V.f tb.sv > build_$V.log 2>&1 || { grep -m12 "%Error" build_$V.log; exit 1; }
