#!/bin/bash
# rg.sh <OLD|NEW> <programs>: random regression of the Snitch core, one line per configuration
cd $(dirname $0); V=$1; N=$2; f=0
for c in alu,mul,br lw,sw,lb,sb amo,lrsc,lw,sw fp,fx,flw fph,flh fsw,flw fsw,fsh,lw,flh sw,flw,sb sw,vle vse,lw flw,vse fsw,vle vle,sw,vop vle,amo csr,alu csr,fp fx,csr fx,mul,lw exc,lw,sw,fence; do python3 sn.py $V 1 $N on=$c max=2 || f=1; done
python3 sn.py $V 1 $((4*N)) max=3 || f=1
python3 sn.py $V 1 $((4*N)) irq=1 max=3 || f=1
for c in amo,alu sw,fence,alu lw,sw,mul csr,alu flw,fsw,amo vle,vse,sw; do python3 sn.py $V 1 $N on=$c irq=1 max=2 || f=1; done
exit $f
