#!/usr/bin/env bash
# Usage: run.sh OLD|NEW
set -euo pipefail
V=${1:-NEW}
Here=$(dirname "$(realpath "$0")")
Root=$BUGHUNT/noc
I=$Root/.bender/git/checkouts/idma-2c1d5b32461e2165
cd "$Root"; set +u; source $MMAP/scripts/env.sh > /dev/null; set -u
cd "$Here"; mkdir -p "src_$V"
if [ "$V" = OLD ]; then git -C "$I" show HEAD:src/backend/tpl/idma_backend.sv.tpl > src_OLD/idma_backend.sv.tpl
else cp "$I/src/backend/tpl/idma_backend.sv.tpl" src_NEW/; fi
for id in r_axi_w_obi r_obi_w_axi; do
  python3 "$I/util/gen_idma.py" --entity backend --tpl "src_$V/idma_backend.sv.tpl" --db "$I"/src/db/*.yml --ids $id --fids > "src_$V/idma_backend_$id.sv"
done
sed "s#$MMAP/n_v-mesh#$Root#" $MMAP/lint/synth.f \
  | sed '/+define+SYNTHESIS/d' > "files_$V.f"
# The first definition of a module wins in Verilator
sed -i "s#^\(.*/target/rtl/idma_generated.sv\)#$Here/src_$V/idma_backend_r_axi_w_obi.sv\n$Here/src_$V/idma_backend_r_obi_w_axi.sv\n\1#" "files_$V.f"
verilator --binary --timing --assert -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-BLKANDNBLK -Wno-ENUMVALUE -Wno-MODDUP \
  -DCOMMON_CELLS_ASSERTS_OFF --top-module tb --Mdir "obj_$V" -j 2 -f "files_$V.f" tb.sv > "build_$V.log" 2>&1 \
  || { grep -m12 "%Error" "build_$V.log"; exit 1; }
echo -n "$V: "; "./obj_$V/Vtb" | grep -v '^- '
"./obj_$V/Vtb" +nozero | grep -v '^- '
