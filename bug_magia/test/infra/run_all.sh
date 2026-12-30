#!/bin/bash
#SBATCH -J bh_infra
#SBATCH -n 1
#SBATCH --cpus-per-task=4
#SBATCH --mem=12G
#SBATCH --time=01:00:00
#SBATCH -o run_all.log
# Every proof on the old and on the new RTL, then the 8x8 tree with one fix reverted at a time, then the lint of the tile
O=$BUGHUNT/out/infra
I=$BUGHUNT/infra
F=$I/.bender/git/checkouts/fractal_sync-8592f54707963036
export TMPDIR=$(mktemp -d ${SCRATCH:-/tmp}/bh_infra.XXXXXX)
cd $I; source $MMAP/scripts/env.sh > /dev/null 2>&1
for t in tb_fsync_tree tb_fsync_nbr tb_dbg_resume tb_eu_clear tb_spatz_clk; do
  for v in OLD NEW; do echo "== $t $v"; bash $O/$t/run.sh $v 2>&1 | grep -v '^- ' | grep -v '^ok' | tail -9; done
done
for c in ctrl spatz cluster; do echo "== tb_icache $c"; bash $O/tb_icache/run.sh NEW $c 2>&1 | grep -v '^- ' | tail -3; done
export N=8
bash $O/ablation/abl.sh $O/ablation $O $F noF2 hw/fractal_sync_mp_rf.sv
bash $O/ablation/abl.sh $O/ablation $O $F noF3 hw/fractal_sync_remote_rf.sv
bash $O/ablation/abl.sh $O/ablation $O $F noF4 hw/trees/fractal_sync_8x8.sv
echo "== lint of magia_tile"
grep -v 'define+SYNTHESIS' $MMAP/lint/synth.f | sed "s#$MMAP/n_v-mesh#$I#" > $O/ablation/lint.f
verilator --lint-only --timing -Wall -Wno-fatal --top-module magia_tile -f $O/ablation/lint.f > $O/ablation/lint.log 2>&1; echo "exit $?"
grep -c '%Error' $O/ablation/lint.log; grep -E '%(Error|Warning).*(magia_isle.sv|fractal_sync_remote_rf|fractal_sync_mp_rf|fractal_sync_neighbor|dm_csrs|dm_mem|event_unit_core)' $O/ablation/lint.log | cut -c1-230 | grep -E 'Error|LATCH|MULTIDRIVEN|UNOPT|spatz_open|spatz_busy|same_sig|written_hart|clear_resumeack' | head -20
rmdir $TMPDIR 2>/dev/null; echo DONE
