source "$(dirname "$0")/../common.sh"
C=cluster_icache-ab98446e531e238b
# Third argument: ctrl, spatz or cluster, the three configurations of MAGIA
case ${2:-ctrl} in
  ctrl)    P="-GP=1 -GL0=32 -GLW=128 -GLC=32 -GWC=32 -GSER=1 -GOUTST=4";;
  spatz)   P="-GP=1 -GL0=8 -GLW=256 -GLC=32 -GWC=2 -GSER=0 -GOUTST=2 -GEARLY=7";;
  cluster) P="-GP=8 -GL0=16 -GLW=256 -GLC=32 -GWC=4 -GSER=1 -GOUTST=4";;
esac
echo "$R/common_cells-9e86aa7d32be867b/src/cf_math_pkg.sv" >> $OBJ/run.f
echo "$R/axi-d9b1c9e2b697ad6b/src/axi_pkg.sv" >> $OBJ/run.f
echo "$R/tech_cells_generic-f438fbeea5549eb1/src/rtl/tc_clk.sv" >> $OBJ/run.f
echo "$R/scm-d3bc5edc5efbbaa4/fpga_scm/register_file_1r_1w.sv" >> $OBJ/run.f
src $C src/snitch_icache_pkg.sv src/riscv_instr_branch.sv src/multi_accept_rr_arb.sv src/snitch_icache_l0.sv src/snitch_icache_refill.sv \
  src/snitch_icache_lfsr.sv src/snitch_icache_lookup_parallel.sv src/snitch_icache_lookup_serial.sv src/snitch_icache_handler.sv src/snitch_icache.sv
run -DTARGET_VERILATOR $P
