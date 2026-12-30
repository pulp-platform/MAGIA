#!/usr/bin/env bash
# lr.w of Spatz on its own L1: run.sh OLD writes the word, run.sh NEW leaves it unchanged
source "$(dirname "$0")/../common.sh"
src $M hw/tile/converters/tcdm2obi.sv
echo $M/hw/tile/converters/obi2hci.sv >> $OBJ/run.f
echo $M/hw/tile/converters/hci2obi.sv >> $OBJ/run.f
run
