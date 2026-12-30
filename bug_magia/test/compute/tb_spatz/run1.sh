#!/bin/bash
# run1.sh <OLD|NEW> <prog> [plusargs]
cd $(dirname $0); v=$1; p=$2; shift 2; ./prog.sh $p.c && ./obj_$v/Vtb +hex=$p.hex "$@" 2>&1 | grep -E "OUT|EXIT|TIMEOUT|rror|ssert" | head -${N:-60}
