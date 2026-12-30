#!/bin/bash
# lint.sh: Verilator -Wall on the changed modules, OLD against NEW, run it on a node with tb_spatz/job.sh 2 16G 0:15:00 ./lint.sh
cd $(dirname $0)/tb_spatz; W=${TMPDIR:-/tmp}
for t in spatz reqrsp2obi snitch cv32e40px_controller redmule_scheduler; do
  for V in OLD NEW; do
    . ./files.sh $V $PWD/files_$V.f
    { grep -E "^\+" files_$V.f; grep -E "^/" files_$V.f | grep -E "_pkg\.sv$|_package\.sv$|riscv_instr\.sv$|/defs_" | grep -v "_tb\.\|_test"; grep -E "^/" files_$V.f | grep -vE "_pkg\.sv$|_package\.sv$|riscv_instr\.sv$|/defs_" | sed 's/^/-v /'; } > $W/l_$V.f
    verilator --lint-only -Wall -Wno-fatal --top-module $t -f $W/l_$V.f > $W/$t.$V 2>&1
    grep -E "^%(Warning|Error)" $W/$t.$V | grep -E "spatz_(vlsu|vfu|vsldu|controller|decoder|fpu_sequencer|pkg)\.sv|/spatz\.sv|reqrsp2obi|snitch\.sv|cv32e40px_controller|redmule_scheduler" |
      sed -E 's#/[^ ]*/##; s/:[0-9]+:[0-9]+:/:/' | sort > $W/$t.$V.w
  done
  echo "== $t: $(grep -c %Error $W/$t.NEW) errors, warnings of the changed files $(wc -l < $W/$t.OLD.w) -> $(wc -l < $W/$t.NEW.w), new ones:"
  comm -13 $W/$t.OLD.w $W/$t.NEW.w | cut -c1-200 | head -20; grep -m2 %Error $W/$t.NEW
done
