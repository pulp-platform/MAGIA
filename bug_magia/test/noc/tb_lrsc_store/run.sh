#!/usr/bin/env bash
# Usage: run.sh OLD|NEW
set -euo pipefail
V=${1:-NEW}
Here=$(dirname "$(realpath "$0")")
Root=$BUGHUNT/noc
Ck=$Root/.bender/git/checkouts
I=$Ck/obi-d599a43618ffa0c7; C=$Ck/common_cells-9e86aa7d32be867b
cd "$Root"; set +u; source $MMAP/scripts/env.sh > /dev/null; set -u
cd "$Here"; mkdir -p "src_$V"
if [ "$V" = OLD ]; then git -C "$I" show HEAD:src/obi_atop_resolver.sv > src_OLD/obi_atop_resolver.sv
else cp "$I/src/obi_atop_resolver.sv" src_NEW/; fi
verilator --binary --timing --assert -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-BLKANDNBLK -Wno-ENUMVALUE \
  +define+TARGET_SYNTHESIS -DCOMMON_CELLS_ASSERTS_OFF -I"$I/include" -I"$C/include" \
  --top-module tb --Mdir "obj_$V" -j 2 -y "$C/src" "$C/src/cf_math_pkg.sv" "$I/src/obi_pkg.sv" "src_$V/obi_atop_resolver.sv" \
  tb.sv > "build_$V.log" 2>&1 || { grep -m12 "%Error" "build_$V.log"; exit 1; }
echo -n "$V: "; "./obj_$V/Vtb" | grep -v '^- '
