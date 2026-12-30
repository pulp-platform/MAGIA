#!/bin/bash
# run.sh <OLD|NEW>: halt and single step on cv.elw, run it with ../tb_spatz/job.sh on a node
cd $(dirname $0); V=$1; R=$BUGHUNT/compute/.bender/git/checkouts/cv32e40px-f8d84f59b8248c24
W=${TMPDIR:-/tmp}/elw_$V; mkdir -p $W
git -C $R show HEAD:rtl/cv32e40px_controller.sv > $W/old.sv
C=$R/rtl/cv32e40px_controller.sv; [ $V = OLD ] && C=$W/old.sv
F=$(for f in alu alu_div aligner compressed_decoder cs_registers decoder int_controller ex_stage hwloop_regs id_stage if_stage load_store_unit mult prefetch_buffer \
  prefetch_controller obi_interface core apu_disp popcnt ff_one sleep_unit fifo x_disp register_file_ff; do echo $R/rtl/cv32e40px_$f.sv; done)
P=$R/rtl/include
verilator --binary --timing --top-module tb --Mdir $W/obj -j ${SLURM_CPUS_PER_TASK:-1} --assert -Wno-fatal -Wno-lint -Wno-style +incdir+$P \
  $P/cv32e40px_core_v_xif_pkg.sv $P/cv32e40px_apu_core_pkg.sv $P/cv32e40px_fpu_pkg.sv $P/cv32e40px_pkg.sv $F $R/bhv/cv32e40px_sim_clock_gate.sv $C tb.sv > $W/build.log 2>&1 || { grep -m9 %Error $W/build.log; exit 2; }
fail=0
# name, handler entries, halt cycle, event cycle, expected output
check() {
  clang --target=riscv32-unknown-elf -march=rv32ima_zicsr -mabi=ilp32 -nostdlib -x assembler-with-cpp -DSTEP=$2 -DLOOP=${6:-100} -fuse-ld=lld -Wl,-Ttext=0,--image-base=0 prog.S -o $W/p.elf 2> $W/cc.log || { cat $W/cc.log; exit 2; }
  llvm-objcopy -O binary $W/p.elf $W/p.bin
  python3 -c "import sys,struct; b=open('$W/p.bin','rb').read(); print('\n'.join('%08x'%x for x, in struct.iter_unpack('<I', b + b'\0' * (-len(b) % 4))))" > $W/p.hex
  o=$($W/obj/Vtb +hex=$W/p.hex +halt_at=$3 +event_at=$4 | grep -E "done|cause|rror" | paste -s -d';')
  e=$(llvm-objdump -t $W/p.elf | awk '$NF=="elw"{print $1}')
  o=${o//$e/ELW}; o=${o//$(printf %08x $((0x$e + 4)))/ELW+4}; o=${o//$(printf %08x $((0x$e + 8)))/ELW+8}
  if [ "$o" = "$5" ]; then echo "$V $1: pass"; else echo "$V $1: FAIL"; echo "  got      $o"; echo "  expected $5"; fail=1; fi
}
check "halt while waiting" 1 600 900 "done 1 entries 1 event reads 1;cause 3 dpc ELW"
check "step over a pending event" 9 8 4 "done 1 entries 9 event reads 1;cause 3 dpc 00000110;cause 4 dpc 00000114;cause 4 dpc 00000118;cause 4 dpc 0000011c;cause 4 dpc ELW;cause 4 dpc ELW+4;cause 4 dpc ELW+8;cause 4 dpc 0000012c;cause 4 dpc 00000130" 1
check "step onto a wait" 9 8 900 "done 1 entries 9 event reads 1;cause 3 dpc 00000110;cause 4 dpc 00000114;cause 4 dpc 00000118;cause 4 dpc 0000011c;cause 4 dpc ELW;cause 4 dpc ELW+4;cause 4 dpc ELW+8;cause 4 dpc 0000012c;cause 4 dpc 00000130" 1
exit $fail
