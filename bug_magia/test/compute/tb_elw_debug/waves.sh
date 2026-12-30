#!/bin/bash
# waves.sh: waveforms of the two cv.elw bugs on OLD, elw_halt.vcd and elw_step.vcd in this folder
cd $(dirname $0); sed 's#--assert#--assert --trace-vcd --trace-structs#; s#\$W/obj/Vtb#$W/obj/Vtb +vcd=$PWD/elw_$(echo $1 | tr " " _).vcd#' run.sh > .w.sh; bash .w.sh ${1:-OLD}; rm .w.sh; ls -la *.vcd
