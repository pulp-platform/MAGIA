#!/usr/bin/env bash
# sc.w of Spatz on its own L1, behind the obi_cut of tcdm2hci_atomic: run.sh OLD returns memory data, run.sh NEW passes
# Same testbench as tb_lr, here only the resolver changes
source "$(dirname "$0")/../common.sh"
TBFILE=$TB/../tb_lr/tb.sv
src $R/obi-d599a43618ffa0c7 src/obi_atop_resolver.sv
echo $M/hw/tile/converters/obi2hci.sv >> $OBJ/run.f
echo $M/hw/tile/converters/hci2obi.sv >> $OBJ/run.f
run
