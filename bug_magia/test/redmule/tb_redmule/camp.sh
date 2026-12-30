#!/bin/bash
# camp.sh <OLD|NEW>: the sweeps that cover sizes, operations, formats, stalls and queued jobs
cd $(dirname $0); s="python3 sweep.py $1"; n=${N:-400}
t() { echo "== $*"; $s --n $n "$@"; }
t --seed 11
t --seed 12 --gap 30 1
t --seed 13 --gap 5 40
t --seed 14 --special
t --seed 15 --ops 2,3,4,5,6,7
t --seed 16 --ops 2,3,4,5,6,7 --gap 30 3 --special
t --seed 17 --offs
t --seed 18 --offs --gap 30 3 --ops 0,1,2,3
t --seed 19 --queue 2
t --seed 20 --queue 2 --gap 30 6
t --seed 21 --queue 2 --gap 5 60
t --seed 22 --queue 2 --gap 30 6 --ops 0,1,2,3,4,5,6,7 --offs
t --seed 23 --fmt 0,2 --even
t --seed 24 --fmt 0,2
t --seed 25 --max 100 --gap 10 4
