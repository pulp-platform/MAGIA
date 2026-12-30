#!/bin/bash
# run.sh <OLD|NEW|RMx> [case]: one test per bug, RMx is the patched RTL without the fix RMx (build.sh <variant> first)
# VCD=<dir> writes <case>_<variant>.vcd there (build with WAVES=1)
cd $(dirname $0); V=$1; f=0
sweep() { n=$1; shift; r=$(python3 sweep.py $V "$@" ${VCD:+--vcd $VCD/${n}_$V.vcd} 2>&1) && s=PASS || s=FAIL; echo "$r" | grep "^  \["| head -4 | cut -c1-190; }
regs() { r=$(python3 regs.py $V $2 ${VCD:+$VCD/${1}_$V.vcd} 2>&1) && s=PASS || s=FAIL; echo "$r" | grep "^[RE] " | sed 's/^/  /'; }
t() { [ -n "$C" ] && [ "$C" != $1 ] && return; "${@:2:1}" $1 "${@:3}"; [ $s = PASS ] || f=1; echo "$s $1 $V"; }
C=$2
t RM2  sweep --job 0,3,9,6
t RM3  sweep --job 4,8,1,1
t RM4  sweep --job 0,8,16,15,0
t RM5  sweep --job 0,8,16,1 --job 0,8,16,1 --queue 2 --stall 57 40
t RM6  sweep --job 1,16,8,17 --stall 88 12
t RM7  sweep --job 0,8,24,16 --job 0,16,16,1 --queue 2 --gap 5 40 --seed 17
t RM8  sweep --job 0,8,24,64 --gap 30 3 --seed 14
t RM9  sweep --n 342 --seed 21 --queue 2 --gap 5 60 ${VCD:+--window 162800 165200}
t RM10 regs status
t RM11 sweep --job 0,4,8,16 --job 0,4,8,16 --stall 14 12
t HC1a regs read_commit
t HC1b regs read_clear
t HC2  regs clear_state
exit $f
