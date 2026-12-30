source "$(dirname "$0")/../common.sh"
C=cluster_icache-ab98446e531e238b
# The clock gate and its enable come from magia_isle.sv
if [ $V = OLD ]; then git show HEAD:hw/tile/magia_isle.sv > $OBJ/isle.sv; else cp hw/tile/magia_isle.sv $OBJ/isle.sv; fi
sed -n '/^    logic spatz_busy;/,/^    logic spatz_clk_run;/p; /assign spatz_clk_run/p; /tc_clk_gating spatz_clock_gating/,/^    );/p; /Spatz still fetches after its done/,/assign spatz_busy/p' $OBJ/isle.sv > $OBJ/glue.svh
grep -q spatz_clock_gating $OBJ/glue.svh
echo "+incdir+$OBJ" >> $OBJ/run.f
echo "$R/common_cells-9e86aa7d32be867b/src/cf_math_pkg.sv" >> $OBJ/run.f
echo "$R/axi-d9b1c9e2b697ad6b/src/axi_pkg.sv" >> $OBJ/run.f
echo "$R/tech_cells_generic-f438fbeea5549eb1/src/rtl/tc_clk.sv" >> $OBJ/run.f
echo "$R/scm-d3bc5edc5efbbaa4/fpga_scm/register_file_1r_1w.sv" >> $OBJ/run.f
src $C src/snitch_icache_pkg.sv src/riscv_instr_branch.sv src/multi_accept_rr_arb.sv src/snitch_icache_l0.sv src/snitch_icache_refill.sv \
  src/snitch_icache_lfsr.sv src/snitch_icache_lookup_parallel.sv src/snitch_icache_lookup_serial.sv src/snitch_icache_handler.sv src/snitch_icache.sv
run -DTARGET_VERILATOR
