#!/usr/bin/env bash
# Burst read of the Spatz boot ROM (i-cache line refill) through axi_to_reg_v2, with the glue of magia_isle.sv
source "$(dirname "$0")/../common.sh"
echo "-y $R/axi-d9b1c9e2b697ad6b/src -y $R/register_interface-d99b5a8bea25e7b0/src -y $M/hw/tile" >> $OBJ/run.f
if [ $V = OLD ]; then git -C $M show HEAD:hw/tile/magia_isle.sv; else cat $M/hw/tile/magia_isle.sv; fi \
  | sed -n '/spatz_bootrom i_spatz_bootrom/,/assign bootrom_reg_rsp.error/p' > $OBJ/src/glue.svh
echo "+incdir+$OBJ/src" >> $OBJ/run.f
run
