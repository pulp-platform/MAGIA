#!/usr/bin/env bash
# Usage: build_floo.sh <tb dir> OLD|NEW [files...]
set -euo pipefail
Tb=$1; V=$2; shift 2
Root=$BUGHUNT/noc
Ck=$Root/.bender/git/checkouts
F=$Ck/floo_noc-e64fffb2a4a70a93; C=$Ck/common_cells-9e86aa7d32be867b; A=$Ck/axi-d9b1c9e2b697ad6b
Here=$(dirname "$(realpath "$0")")
cd "$Root"; set +u; source $MMAP/scripts/env.sh > /dev/null; set -u
cd "$Tb"; mkdir -p "src_$V"
for f in "$F"/hw/*.sv; do
  b=$(basename "$f")
  if [ "$V" = OLD ]; then git -C "$F" show "HEAD:hw/$b" > "src_$V/$b"; else cp "$f" "src_$V/$b"; fi
done
verilator --binary --timing --assert -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-BLKANDNBLK -Wno-ENUMVALUE \
  +define+TARGET_SYNTHESIS -DCOMMON_CELLS_ASSERTS_OFF -I"$F/hw/include" -I"$A/include" -I"$C/include" \
  --top-module tb --Mdir "obj_$V" -j 2 -y "src_$V" -y "$C/src" -y "$A/src" -y "$Ck/tech_cells_generic-f438fbeea5549eb1/src" \
  "$C/src/cf_math_pkg.sv" "$A/src/axi_pkg.sv" "src_$V/floo_pkg.sv" "$Ck/tech_cells_generic-f438fbeea5549eb1/src/rtl/tc_clk.sv" \
  "$Here/noc_tb_pkg.sv" "$Here/router_dut.sv" "src_$V/floo_alu.sv" "$@" tb.sv > "build_$V.log" 2>&1 || { grep -m12 "%Error" "build_$V.log"; exit 1; }
echo -n "$V: "; "./obj_$V/Vtb" ${SimArgs:-} | grep -v "^- "
