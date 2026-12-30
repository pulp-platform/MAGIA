#!/bin/bash
# lint.sh: Verilator -Wall on redmule and hwpe-ctrl as MAGIA uses them, OLD against NEW
# ENUMVALUE is off, or OLD stops there; the other errors are redmule_inst_decoder.sv (XIF, not used) in both. Run it with ./job.sh 2 16G 0:15:00 ./lint.sh
cd $(dirname $0)/tb_redmule; W=${TMPDIR:-/tmp}; P="_pkg\.sv$|_package\.sv$|riscv_instr\.sv$|/defs_"
for V in OLD NEW; do
  bash ./files.sh $V $PWD/files_$V.f
  { grep -E "^\+" files_$V.f; grep -E "^/" files_$V.f | grep -E "$P" | grep -v "_tb\.\|_test"; grep -E "^/" files_$V.f | grep -vE "$P" | sed 's/^/-v /'; } > $W/$V.f
  verilator --lint-only -Wall -Wno-fatal -Wno-ENUMVALUE --top-module magia_redmule_wrap -f $W/$V.f > $W/$V.log 2>&1
  grep -E "^%(Warning|Error)" $W/$V.log | grep -E "redmule_|hwpe_ctrl_target" | sed -E 's#/[^ ]*/##; s/:[0-9]+:[0-9]+:/:/' | sort > $W/$V.w
  echo "$V: $(grep -c '^%Error' $W/$V.log) errors, $(wc -l < $W/$V.w) messages"
done
echo "new messages:"; comm -13 $W/OLD.w $W/NEW.w | cut -c1-220
