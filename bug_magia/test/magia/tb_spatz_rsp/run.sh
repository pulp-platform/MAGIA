#!/usr/bin/env bash
# Response of the Spatz scalar port that arrives while p_ready is low: run.sh OLD hangs, run.sh NEW passes
source "$(dirname "$0")/../common.sh"
src $M hw/tile/converters/reqrsp2obi.sv
src $M hw/tile/converters/reqrsp64_to_obi32.sv
echo $R/spatz-88ad24e5b62bb0d2/hw/ip/reqrsp_interface/src/reqrsp_demux.sv >> $OBJ/run.f
run
