#!/bin/bash
#SBATCH -J bh_infra2
#SBATCH -n 1
#SBATCH --cpus-per-task=4
#SBATCH --mem=12G
#SBATCH --time=01:00:00
#SBATCH -o run_seeds.log
# API barriers with 20 seeds: original RTL, patched RTL, and one fix reverted at a time
O=$BUGHUNT/out/infra
export TMPDIR=$(mktemp -d ${SCRATCH:-/tmp}/bh_infra.XXXXXX)
bash $O/tb_fsync_tree/run.sh NEW 8 2>&1 | grep '^PASS\|^FAIL\|ERROR'
seeds() {
  local n=0 first='' s r
  for s in $(seq 1 20); do
    r=$($2 +mode=$3 +verilator+seed+$s | grep -m1 ERROR) && { n=$((n+1)); [ -z "$first" ] && first="seed $s: $r"; }
  done
  echo "$1 $3: $n of 20 seeds fail. $first"
}
T=$O/tb_fsync_tree; A=$O/ablation
seeds OLD_4x4 $T/obj_OLD/Vtb api
seeds OLD_8x8 $T/obj_OLD_8/Vtb api
for f in noF2 noF3 noF4; do seeds ${f}_8x8 $A/abl_${f}_8/obj/Vtb api; done
for m in api ring_own_id uniq all; do seeds NEW_4x4 $T/obj_NEW/Vtb $m; seeds NEW_8x8 $T/obj_NEW_8/Vtb $m; done
rmdir $TMPDIR 2>/dev/null; echo DONE
