#!/bin/bash
#SBATCH -J bh_pairs
#SBATCH -n 1
#SBATCH --cpus-per-task=4
#SBATCH --mem=12G
#SBATCH --time=01:00:00
#SBATCH -o run_pairs.log
# 8x8 tree with two fixes reverted at a time, API barriers, different seeds
O=$BUGHUNT/out/infra
I=$BUGHUNT/infra
F=$I/.bender/git/checkouts/fractal_sync-8592f54707963036
export TMPDIR=$(mktemp -d ${SCRATCH:-/tmp}/bh_infra.XXXXXX) N=8
cd $I; source $MMAP/scripts/env.sh > /dev/null 2>&1
rf=hw/fractal_sync_mp_rf.sv rem=hw/fractal_sync_remote_rf.sv tr=hw/trees/fractal_sync_8x8.sv
p() { bash $O/ablation/abl.sh $O/ablation $O $F "$@"; for s in 2 3 4; do echo "$1 api seed $s: $($O/ablation/abl_$1_8/obj/Vtb +mode=api +verilator+seed+$s | grep -v '^-' | tr '\n' ' ')"; done; }
p noI6I5 $rf $rem
p noI6I7 $rf $tr
p noI5I7 $rem $tr
rmdir $TMPDIR; echo DONE
