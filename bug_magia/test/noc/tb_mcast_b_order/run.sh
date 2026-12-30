#!/usr/bin/env bash
# Usage: run.sh OLD|NEW
set -euo pipefail
V=${1:-NEW}
Here=$(dirname "$(realpath "$0")")
Root=$BUGHUNT/noc
F=$Root/.bender/git/checkouts/floo_noc-e64fffb2a4a70a93
cd "$Root"; set +u; source $MMAP/scripts/env.sh > /dev/null; set -u
cd "$Here"; mkdir -p "src_$V"
if [ "$V" = OLD ]; then git -C "$F" show HEAD:hw/floo_nw_chimney.sv > src_OLD/floo_nw_chimney.sv
else cp "$F/hw/floo_nw_chimney.sv" src_NEW/; fi
sed "s#$MMAP/n_v-mesh#$Root#; "'s#^.*/hw/floo_nw_chimney.sv$#'"$Here/src_$V"'/floo_nw_chimney.sv#' \
  $MMAP/lint/synth.f | sed '/+define+SYNTHESIS/d' > "files_$V.f"
verilator --binary --timing --assert -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-BLKANDNBLK -Wno-ENUMVALUE \
  -DCOMMON_CELLS_ASSERTS_OFF --top-module tb --Mdir "obj_$V" -j 2 -f "files_$V.f" tb.sv > "build_$V.log" 2>&1 \
  || { grep -m12 "%Error" "build_$V.log"; exit 1; }
echo -n "$V: "; "./obj_$V/Vtb" | grep -v '^- '
