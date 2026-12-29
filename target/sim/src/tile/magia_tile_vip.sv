/*
 * Copyright (C) 2023-2024 ETH Zurich and University of Bologna
 *
 * Licensed under the Solderpad Hardware License, Version 0.51 
 * (the "License"); you may not use this file except in compliance 
 * with the License. You may obtain a copy of the License at
 *
 *     http://solderpad.org/licenses/SHL-0.51
 *
 * Unless required by applicable law or agreed to in writing, software, hardware
 * and materials distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 * SPDX-License-Identifier: SHL-0.51
 *
 * Authors: Victor Isachi <victor.isachi@unibo.it>
 * 
 * MAGIA Tile Verification IP
 */

module magia_tile_vip
  import magia_tile_pkg::*;
  import magia_pkg::*;
  import magia_tile_tb_pkg::*;
  import floo_axi_nw_mesh_1x2_noc_pkg::*;
#(
  // Timing
  parameter time         CLK_PERIOD = 5ns,
  parameter int unsigned RST_CYCLES = 5,
  parameter real         T_APPL     = 0.1,
  parameter real         T_TEST     = 0.9
)(
  output logic                              clk,
  output logic                              rst_n,
  output logic                              test_mode,
  output logic                              tile_enable,

  output floo_req_t                         noc_south_req_i,
  input  floo_rsp_t                         noc_south_rsp_o,
  output floo_wide_t                        noc_south_wide_i,
  input  floo_req_t                         noc_south_req_o,
  output floo_rsp_t                         noc_south_rsp_i,
  input  floo_wide_t                        noc_south_wide_o,

  output floo_req_t                         noc_east_req_i,
  input  floo_rsp_t                         noc_east_rsp_o,
  output floo_wide_t                        noc_east_wide_i,
  input  floo_req_t                         noc_east_req_o,
  output floo_rsp_t                         noc_east_rsp_i,
  input  floo_wide_t                        noc_east_wide_o,

  output floo_req_t                         noc_north_req_i,
  input  floo_rsp_t                         noc_north_rsp_o,
  output floo_wide_t                        noc_north_wide_i,
  input  floo_req_t                         noc_north_req_o,
  output floo_rsp_t                         noc_north_rsp_i,
  input  floo_wide_t                        noc_north_wide_o,

  output floo_req_t                         noc_west_req_i,
  input  floo_rsp_t                         noc_west_rsp_o,
  output floo_wide_t                        noc_west_wide_i,
  input  floo_req_t                         noc_west_req_o,
  output floo_rsp_t                         noc_west_rsp_i,
  input  floo_wide_t                        noc_west_wide_o,

`ifdef MAGIA_FSYNC
  input  ht_tile_fsync_req_t                ht_fsync_req_o,
  output ht_tile_fsync_rsp_t                ht_fsync_rsp_i,
  input  hn_tile_fsync_req_t                hn_fsync_req_o,
  output hn_tile_fsync_rsp_t                hn_fsync_rsp_i,
  input  vt_tile_fsync_req_t                vt_fsync_req_o,
  output vt_tile_fsync_rsp_t                vt_fsync_rsp_i,
  input  vn_tile_fsync_req_t                vn_fsync_req_o,
  output vn_tile_fsync_rsp_t                vn_fsync_rsp_i,
`endif
  
  output logic                              scan_cg_en,

  output logic[31:0]                        boot_addr,
  output logic[31:0]                        mtvec_addr,
  output logic[31:0]                        dm_halt_addr,
  output logic[31:0]                        dm_exception_addr,
  output logic[31:0]                        mhartid,
  output logic[ 3:0]                        mimpid_patch,

  input  logic[63:0]                        mcycle,
  output logic[63:0]                        time_var,

  output logic[magia_pkg::N_IRQ-1:0]        irq,

  output logic debug_req,  // control-core only
  input  logic                              debug_havereset,
  input  logic                              debug_running,
  input  logic                              debug_halted,
  input  logic                              debug_pc_valid,
  input  logic[31:0]                        debug_pc,

  output logic                              jtag_tck,
  output logic                              jtag_tms,
  output logic                              jtag_trst_n,
  output logic                              jtag_tdi,
  input  logic                              jtag_tdo,

  output logic                              fetch_enable,
  input  logic                              core_sleep,
  output logic                              wu_wfe
);

/*******************************************************/
/**            Hardwired Signals Beginning            **/
/*******************************************************/

  assign test_mode               = 1'b0;
  assign tile_enable             = 1'b1;
  assign noc_east_req_i          = '0;
  assign noc_north_req_i         = '0;
  assign noc_south_req_i         = '0;
  assign scan_cg_en              = 1'b0;
  assign mtvec_addr              = '0;
  assign dm_halt_addr            = '0;
  assign dm_exception_addr       = '0;
  assign mhartid                 = '0;
  assign mimpid_patch            = '0;
  assign debug_req               = 1'b0;
`ifdef MAGIA_FSYNC
  assign ht_fsync_rsp_i          = '0;
  assign hn_fsync_rsp_i          = '0;
  assign vt_fsync_rsp_i          = '0;
  assign vn_fsync_rsp_i          = '0;
`endif

/*******************************************************/
/**               Hardwired Signals End               **/
/*******************************************************/
/**             Clock and Reset Beginning             **/
/*******************************************************/

  // A real 1 -> 0 reset edge with the clock stopped, so 2-state simulators reset every async flop
  localparam time RST_ASSERT_TIME = CLK_PERIOD;
  localparam time CLK_START_TIME  = 2 * CLK_PERIOD;

  initial begin: p_clk_gen
    clk = 1'b0;
    #(CLK_START_TIME);
    forever begin
      clk = 1'b1;
      #(CLK_PERIOD / 2);
      clk = 1'b0;
      #((CLK_PERIOD + 1) / 2);
    end
  end

  initial begin: p_rst_gen
    rst_n = 1'b1;
    #(RST_ASSERT_TIME);
    rst_n = 1'b0;
    repeat (RST_CYCLES) @(negedge clk);
    rst_n = 1'b1;
  end

`ifndef VERILATOR
  // $assertcontrol arguments (IEEE 1800-2012 20.12): control On/Off, unique|unique0|priority checks
  localparam int unsigned ASSERT_ON          = 3;
  localparam int unsigned ASSERT_OFF         = 4;
  localparam int unsigned ASSERT_UNIQUE_PRIO = 32 + 64 + 128;

  // FSM states are X until the reset edge
  initial begin: p_unique_check_gate
    $assertcontrol(ASSERT_OFF, ASSERT_UNIQUE_PRIO);
    #(RST_ASSERT_TIME + 1);
    $assertcontrol(ASSERT_ON, ASSERT_UNIQUE_PRIO);
  end
`endif

/*******************************************************/
/**                Clock and Reset End                **/
/*******************************************************/
/**              TB Subroutines Beginning             **/
/*******************************************************/

  // Preload instruction cache subroutine
  task automatic inst_preload(input string image);
    $readmemh(image, i_l2_mem.i_l2_mem.mem);
  endtask: inst_preload

  // Preload data subroutine
  task automatic data_preload(input string image);
    $readmemh(image, i_l2_mem.i_l2_mem.mem);
  endtask: data_preload

  // rst_n is high at power-up, so wait for the falling edge first
  task wait_for_reset;
    @(negedge rst_n);
    @(posedge rst_n);
    @(posedge clk);
  endtask: wait_for_reset

  task automatic init(input bit[31:0] entry_addr);
    irq          = '0;
    fetch_enable = 1'b0;
    boot_addr    = entry_addr;
    i_l2_mem.i_l2_mem.mem[32'hCCFF_0000] = 8'h00;
    i_l2_mem.i_l2_mem.mem[32'hCCFF_0001] = 8'h00;
    #1000;
  endtask: init

  task automatic elf_run;
    fetch_enable = 1'b1;
    #1000;
  endtask: elf_run

  task automatic wait_for_eoc(output bit[31:0] exit_code);
    while ({i_l2_mem.i_l2_mem.mem[32'hCCFF_0001][3]} == 0)
      #10000;
    if({i_l2_mem.i_l2_mem.mem[32'hCCFF_0001], i_l2_mem.i_l2_mem.mem[32'hCCFF_0000]} != 16'h800)
      exit_code = 32'd1;
    else
      exit_code = 32'd0;
  endtask: wait_for_eoc

/*******************************************************/
/**                 TB Subroutines End                **/
/*******************************************************/
/**                  L2 MEM Beginning                 **/
/*******************************************************/

  magia_l2_mem_wrapper #(
    .NumPorts   ( 1                   ),
    .ApplDelay  ( CLK_PERIOD * T_APPL ),
    .AcqDelay   ( CLK_PERIOD * T_TEST )
  ) i_l2_mem  (
    .clk_i      ( clk             ),
    .rst_ni     ( rst_n           ),
    .noc_req_i  ( noc_west_req_o  ),
    .noc_rsp_o  ( noc_west_rsp_i  ),
    .noc_req_o  ( noc_west_req_i  ),
    .noc_rsp_i  ( noc_west_rsp_o  ),
    .noc_wide_o ( noc_west_wide_i ),
    .noc_wide_i ( noc_west_wide_o )
  );

/*******************************************************/
/**                     L2 MEM End                    **/
/*******************************************************/
/**                 Debugger Beginning                **/
/*******************************************************/

  // Request of a program in L2: {0xDB, 0xDC if it sleeps or 0xDD if it is off, hart of the debug module, tile[15:0]}, then the address of its variables
  localparam bit [31:0] DEBUG_REQ_ADDR = 32'hCCFE_0000;

  magia_jtag_vip #(
    .NumTaps   ( 1            ),
    .TckPeriod ( 2*CLK_PERIOD )
  ) i_jtag (
    .tck_o   ( jtag_tck    ),
    .tms_o   ( jtag_tms    ),
    .trst_no ( jtag_trst_n ),
    .td_o    ( jtag_tdi    ),
    .td_i    ( jtag_tdo    )
  );

  initial begin: p_debugger
    bit [7:0][7:0] request;
    forever begin
      #1000;
      if (i_l2_mem.i_l2_mem.mem.exists(DEBUG_REQ_ADDR + 7) && i_l2_mem.i_l2_mem.mem.exists(DEBUG_REQ_ADDR + 3) &&
          i_l2_mem.i_l2_mem.mem[DEBUG_REQ_ADDR + 3] inside {8'hDB, 8'hDC, 8'hDD}) begin
        for (int unsigned i = 0; i < 8; i++) request[i] = i_l2_mem.i_l2_mem.mem[DEBUG_REQ_ADDR + i];
        i_l2_mem.i_l2_mem.mem[DEBUG_REQ_ADDR + 3] = 8'h00;
        if (request[3] == 8'hDD) i_jtag.check_off_hart({request[1], request[0]}, request[2]);
        else i_jtag.debug_hart({request[1], request[0]}, request[2], request[7:4], request[3] == 8'hDC);
      end
    end
  end

/*******************************************************/
/**                    Debugger End                   **/
/*******************************************************/
/**                 Printing Beginning                **/
/*******************************************************/

int errors = -1;
bit stdio_ready  = 0;
bit stderr_ready = 0;
always @(posedge clk) begin: print_monitor
  if ((i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].aw.addr == 32'hFFFF0000) && (i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].aw_valid)) stderr_ready = 1'b1;
  if ((i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].aw.addr == 32'hFFFF0004) && (i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].aw_valid)) stdio_ready  = 1'b1;
  if ((i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].w_valid) && stderr_ready) begin
    // NOTE: This is stupid! But unless we keep track of the outstanding AXI writes (which would require some logic) this should work,
    //       unless other modules (not related to the print function) transfer bytes (instead of words) to the L2
    if (i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].w.data < 256 && i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].w.data > 0) begin
      errors       = i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].w.data;
      stderr_ready = 1'b0;
    end
  end
  if ((i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].w_valid) && stdio_ready) begin
    // NOTE: This is stupid! But unless we keep track of the outstanding AXI writes (which would require some logic) this should work,
    //       unless other modules (not related to the print function) transfer bytes (instead of words) to the L2
    if (i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].w.data < 256 && i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].w.data > 0) begin
      $write("%c", i_magia_tile.i_magia_isle.i_axi_xbar.mst_ports_req_o[0].w.data);
      stdio_ready = 1'b0;
    end
  end
end

/*******************************************************/
/**                    Printing End                   **/
/*******************************************************/
/**                  Timer Beginning                  **/
/*******************************************************/

initial time_var = 0;

always @(negedge clk) begin: timer
  time_var = time_var + CLK_PERIOD;
end

/*******************************************************/
/**                     Timer End                     **/
/*******************************************************/
/**           Instruction Monitor Beginning           **/
/*******************************************************/

`ifdef PROFILE_DETAILED
  bit[31:0] curr_instr;
  assign curr_instr = i_magia_tile.i_magia_isle.i_ctrl_core.i_cv32e40px_top.core_i.id_stage_i.instr_rdata_i;
  always @(curr_instr) begin: instr_reporter
    if (curr_instr == 32'h50500013) $display("[TB] detected sentinel instruction at time %0dns", time_var);
  end
`endif

`ifdef PROFILE_SENTINEL
  localparam time sentinel_overhead = CLK_PERIOD; // Overhead of the sentinel start/end pair
  bit[31:0] curr_instr_wb;
  time start_sentinel[$];
  time end_sentinel[$];
  time sentinel_latency;
  assign curr_instr_wb = i_magia_tile.i_magia_isle.i_ctrl_core.i_cv32e40px_top.core_i.wb_valid ?
  i_magia_tile.i_magia_isle.i_ctrl_core.i_cv32e40px_top.core_i.instr_rdata_id : '0;
  always @(curr_instr_wb) begin: instr_wb_reporter
    if (curr_instr_wb == 32'h5AA00013) begin
      start_sentinel.push_back($time);
      $display("[TB] Detected sentinel start instruction in WB stage at time %0dns", $time);
    end
    if (curr_instr_wb == 32'h5FF00013) begin
      end_sentinel.push_back($time);
      $display("[TB] Detected sentinel end instruction in WB stage at time %0dns", $time);

      if (start_sentinel.size() < 1) begin
        $error("[TB] Detected sentinel end instruction without corresponding sentinel start instruction");
        end_sentinel.pop_back();
      end else begin
        sentinel_latency = end_sentinel.pop_back() - start_sentinel.pop_back() - sentinel_overhead;
        $display("[TB] Detected sentinel start-end pair with latency %0tns (%0d clock cycles)", sentinel_latency, sentinel_latency/CLK_PERIOD);
      end
    end
  end
`endif

/*******************************************************/
/**              Instruction Monitor End              **/
/*******************************************************/

endmodule: magia_tile_vip
