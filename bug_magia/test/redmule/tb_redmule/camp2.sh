#!/bin/bash
# camp2.sh <OLD|NEW>: soft clear in a job, deep queues with ACQUIRE, late commits, large jobs
cd $(dirname $0); s="python3 sweep.py $1"; n=${N:-400}
t() { echo "== $*"; $s --n $n "$@"; }
t --seed 31 --abort 1500
t --seed 32 --abort 1500 --gap 30 6
t --seed 33 --abort 1500 --gap 5 60 --queue 2 --ops 0,1,2,6 --offs
t --seed 34 --queue 5 --acquire
t --seed 35 --queue 5 --acquire --gap 20 5 --ops 0,1,3,4 --offs
t --seed 36 --queue 2 --late 60 --gap 20 5
t --seed 37 --queue 2 --late 400 --gap 60 2
t --seed 38 --fmt 0,1,2 --ops 0,1,2,3,4,5,6,7 --gap 25 8 --queue 2
t --seed 39 --special --gap 20 20 --max 64
t --seed 40 --gap 80 3 --max 24
