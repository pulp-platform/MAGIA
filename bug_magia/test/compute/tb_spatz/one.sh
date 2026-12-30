#!/bin/bash
# one.sh <OLD|NEW> <classes> <seed> [plusargs]: shrink one random program and trace it
cd $(dirname $0); d=$TMPDIR/one; export FUZZ_DIR=$d FUZZ_SHRINK=1
v=$1 c=$2 s=$3; shift 3; python3 fuzz.py $v $s 1 $c "$@"
./obj_$v/Vtb +hex=$d/m$s.hex +l1hex=$d/m$s.l1 +dump=$d/m.out +timeout=${TO:-1500} +dbg=${DBG:-1} "$@" > one.log 2>&1; awk '{k=$0; sub(/^[0-9]+/,"",k); if ($0 ~ /ISSUE/) f=1; if (f && !(k in last && last[k]>=NR-6)) print; last[k]=NR}' one.log | tail -n +${B:-1} | head -${L:-60}
