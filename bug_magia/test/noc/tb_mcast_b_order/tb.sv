/*
 * Copyright (C) 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT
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
 * Author: Luca Balboni, Fondazione Chips-IT
 *
 * A wide multicast, then a unicast to the same tile, through the chimney of hw/tile/magia_tile.sv
 */

module tb;
  import magia_tile_pkg::*;
  import magia_pkg::*;
  import floo_pkg::*;
  import magia_noc_pkg::*;

  logic clk, rst_n;
  axi_wide_data_slv_req_t axi_req;
  axi_wide_data_slv_rsp_t axi_rsp;
  floo_req_t  req_out;
  floo_rsp_t  rsp_in, rsp_out;
  floo_wide_t wide_in, wide_out;

  floo_nw_chimney #(
    .AxiCfgN              ( AxiCfgN                                  ),
    .AxiCfgW              ( AxiCfgW                                  ),
    .ChimneyCfgN          ( set_ports(ChimneyDefaultCfg, 1'b1, 1'b1) ),
    .ChimneyCfgW          ( set_ports(ChimneyDefaultCfg, 1'b1, 1'b1) ),
    .RouteCfg             ( RouteCfg                                 ),
    .id_t                 ( id_t                                     ),
    .rob_idx_t            ( rob_idx_t                                ),
    .hdr_t                ( hdr_t                                    ),
    .sam_rule_t           ( collective_sam_rule_t                    ),
    .sam_idx_t            ( collective_idx_t                         ),
    .mask_sel_t           ( collective_mask_sel_t                    ),
    .Sam                  ( CollectiveSam                            ),
    .user_wide_struct_t   ( axi_wide_data_slv_user_t                 ),
    .user_narrow_struct_t ( axi_narrow_data_slv_user_t               ),
    .axi_narrow_in_req_t  ( axi_narrow_data_slv_req_t                ),
    .axi_narrow_in_rsp_t  ( axi_narrow_data_slv_rsp_t                ),
    .axi_narrow_out_req_t ( axi_narrow_data_mst_req_t                ),
    .axi_narrow_out_rsp_t ( axi_narrow_data_mst_rsp_t                ),
    .axi_wide_in_req_t    ( axi_wide_data_slv_req_t                  ),
    .axi_wide_in_rsp_t    ( axi_wide_data_slv_rsp_t                  ),
    .axi_wide_out_req_t   ( axi_wide_data_mst_req_t                  ),
    .axi_wide_out_rsp_t   ( axi_wide_data_mst_rsp_t                  ),
    .floo_req_t           ( floo_req_t                               ),
    .floo_rsp_t           ( floo_rsp_t                               ),
    .floo_wide_t          ( floo_wide_t                              )
  ) i_dut (
    .clk_i                ( clk      ),
    .rst_ni               ( rst_n    ),
    .test_enable_i        ( 1'b0     ),
    .sram_cfg_i           ( '0       ),
    .axi_narrow_in_req_i  ( '0       ),
    .axi_narrow_in_rsp_o  (          ),
    .axi_narrow_out_req_o (          ),
    .axi_narrow_out_rsp_i ( '0       ),
    .axi_wide_in_req_i    ( axi_req  ),
    .axi_wide_in_rsp_o    ( axi_rsp  ),
    .axi_wide_out_req_o   (          ),
    .axi_wide_out_rsp_i   ( '0       ),
    .id_i                 ( CollectiveSam[SamNumRules-1].idx.id ),
    .route_table_i        ( '0       ),
    .floo_req_o           ( req_out  ),
    .floo_rsp_i           ( rsp_in   ),
    .floo_wide_o          ( wide_out ),
    .floo_req_i           ( floo_req_t'{ready: 1'b1, default: '0} ),
    .floo_rsp_o           ( rsp_out  ),
    .floo_wide_i          ( wide_in  )
  );

  initial begin
    clk = 1'b0;
    forever #5ns clk = ~clk;
  end

  int unsigned errors, aw_seen;
  int unsigned out_mcast, out_ucast;
  hdr_t last_hdr;

  always @(posedge clk) begin
    if (rst_n && wide_out.valid && wide_in.ready && wide_out.wide.generic.hdr.axi_ch == WideAw) begin
      aw_seen <= aw_seen + 1;
      last_hdr <= wide_out.wide.generic.hdr;
      if (wide_out.wide.generic.hdr.collective_mask != '0) out_mcast++;
      else out_ucast++;
      if (out_mcast != 0 && out_ucast != 0) begin
        errors++;
        $display("multicast and unicast writes with the same AXI ID are in flight together");
      end
    end
  end

  task automatic write(logic [31:0] addr, logic [31:0] mask, logic [3:0] op);
    @(negedge clk);
    axi_req.aw = '0;
    axi_req.aw.addr = addr;
    axi_req.aw.size = 3'd5;
    axi_req.aw.burst = axi_pkg::BURST_INCR;
    axi_req.aw.user.collective_mask = mask;
    axi_req.aw.user.collective_op = op;
    axi_req.aw_valid = 1'b1;
    do @(posedge clk); while (!axi_rsp.aw_ready);
    @(negedge clk);
    axi_req.aw_valid = 1'b0;
    axi_req.w = '0;
    axi_req.w.strb = '1;
    axi_req.w.last = 1'b1;
    axi_req.w_valid = 1'b1;
    do @(posedge clk); while (!axi_rsp.w_ready);
    @(negedge clk);
    axi_req.w_valid = 1'b0;
  endtask

  task automatic send_b(logic mcast);
    @(negedge clk);
    rsp_in.rsp = '0;
    rsp_in.rsp.wide_b.hdr.axi_ch = WideB;
    rsp_in.rsp.wide_b.hdr.last = 1'b1;
    rsp_in.valid = 1'b1;
    do @(posedge clk); while (!rsp_out.ready);
    @(negedge clk);
    rsp_in.valid = 1'b0;
    if (mcast) out_mcast--;
    else out_ucast--;
  endtask

  localparam logic [31:0] Base = 32'h2000_0000;
  localparam logic [31:0] AllMask = 32'h01E0_0000;

  initial begin
    errors = 0; aw_seen = 0; out_mcast = 0; out_ucast = 0;
    axi_req = '0;
    axi_req.b_ready = 1'b1;
    rsp_in = '0;
    rsp_in.ready = 1'b1;
    wide_in = '0;
    wide_in.ready = 1'b1;
    rst_n = 1'b0;
    repeat (5) @(negedge clk);
    rst_n = 1'b1;
    fork
      begin
        // Two multicasts to the same set stay pipelined, the unicast waits for their B
        write(Base, AllMask, Multicast);
        write(Base + 32'h1000, AllMask, Multicast);
        write(Base, AllMask, Unicast);
      end
      begin
        repeat (60) @(negedge clk);
        if (out_mcast != 2) begin errors++; $display("%0d multicasts sent, expected 2", out_mcast); end
        send_b(1'b1);
        send_b(1'b1);
        repeat (20) @(negedge clk);
        if (aw_seen != 3) begin errors++; $display("%0d writes sent, expected 3", aw_seen); end
      end
    join
    $display("%s errors=%0d", errors == 0 ? "PASS" : "FAIL", errors);
    $finish;
  end

  initial begin
    #100us;
    $display("FAIL timeout writes=%0d", aw_seen);
    $finish;
  end
endmodule
