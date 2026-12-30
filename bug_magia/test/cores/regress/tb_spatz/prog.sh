#!/bin/bash
# prog.sh <file.c>: compile a program into <file>.hex
cd $(dirname $0); n=${1%.c}
clang --target=riscv32-unknown-elf -mcpu=generic-rv32 -march=${MARCH:-rv32imafzfh_zve32f_zvfh_zvl256b} -menable-experimental-extensions -mabi=ilp32f \
  -O2 -w -fno-vectorize -fno-slp-vectorize -mno-implicit-float -nostdlib -ffreestanding -fno-builtin -fuse-ld=lld -T link.ld crt.S $n.c -o $n.elf || exit 1
llvm-objdump -d $n.elf > $n.dump
llvm-objcopy -O binary -j .text -j .rodata $n.elf $n.bin
python3 - $n <<'P'
import sys,struct
n=sys.argv[1]; b=open(n+'.bin','rb').read(); b+=b'\0'*(-len(b)%4)
open(n+'.hex','w').write('\n'.join('%08x'%w for w, in struct.iter_unpack('<I',b))+'\n')
P
