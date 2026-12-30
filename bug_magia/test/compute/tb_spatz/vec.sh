#!/bin/bash
# vec.sh <OLD|NEW> <seed> [plusargs]: random vector instructions against numpy
cd $(dirname $0); v=$1; s=$2; shift 2
python3 gen_vec.py $s && N=2000 ./run1.sh $v vec "$@" > vec_$v.out; tail -1 vec_$v.out
grep -E -A3 "OUT e0" vec_$v.out | sed 's/OUT //' | grep -v "^--" | paste - - - - | while read a b c d; do echo "$a $b got $c exp $d $(grep -oE "// $(( (0x$a >> 8) & 0xffff )): .*" vec.c)"; done
