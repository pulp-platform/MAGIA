#!/bin/bash
# run.sh <OLD|NEW>: all proofs of the cv32e40px bugs, run it on a node with  ../job.sh 14 24G 0:30:00 'tb_cv32/run.sh NEW'
cd $(dirname $0); V=$1; [ -x obj_$V/Vtb ] || ./build.sh $V || exit 2
f=0; python3 directed.py $V || f=1; ./rg.sh $V ${N:-200} || f=1; exit $f
