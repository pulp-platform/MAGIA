#!/bin/bash
# rg.sh <OLD|NEW> <programs>: random regression, one line per configuration
cd $(dirname $0); V=$1; N=$2; export ANY=1; f=0
r() { python3 fuzz.py $V 1 $N "$@" max=3 || f=1; }
r; r dbg=1; STEP=1 r dbg=1; r irq=1
for c in elw,alu csr,alu mst,csr elw,csr,fp,exc; do r on=$c; STEP=1 r on=$c dbg=1; r on=$c irq=1; done
exit $f
