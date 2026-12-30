#!/bin/bash
# sweep.sh <OLD|NEW> <count> [plusargs]: one line per class of programs
cd $(dirname $0); v=$1; n=$2; shift 2
for c in int fp int,fp fp,fpnc int,ld fp,ld ld,st int,ld,st fp,ld,st int,lds int,ld,sts int,ldx int,ld,sld int,redi fp,redf fp,redld int,fp,lmul,sew fp,ld,over,lmul int,wid,nar fp,cmp,mask int,fp,mvx int,vl0; do
  FUZZ_SHRINK=0 python3 fuzz.py $v 1 $n $c "$@" | tail -1
done
