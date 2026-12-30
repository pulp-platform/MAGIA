#!/bin/bash
# run.sh <OLD|NEW>: all proofs of the Spatz bugs, run it on a node with
#   ./job.sh 4 16G 0:20:00 "tb_spatz/run.sh NEW"
cd $(dirname $0); V=$1; f=0; export FUZZ_DIR=${TMPDIR:-/tmp}/cases_$V
[ -x obj_$V/Vtb ] || ./build.sh $V || exit 2
o=$(N=100 ./run1.sh $V scalar); [[ "$o" == *"EXIT 0"* ]] && echo "$V scalar         pass" || { echo "$V scalar         FAIL $(echo "$o" | grep -c OUT) output lines"; f=1; }
for b in 0 12 20; do
  o=$(./run1.sh $V obi_order +l1_block=$b); [[ "$o" == *"EXIT 0"* ]] && echo "$V obi_order $b    pass" || { echo "$V obi_order $b    FAIL $o"; f=1; }
done
python3 cases.py $V || f=1
exit $f
