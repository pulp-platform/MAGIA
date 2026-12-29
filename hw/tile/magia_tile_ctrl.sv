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
 * Global registers of the tile (hw/rdl/magia_tile_ctrl.rdl), between the narrow NoC and the isle, and the way
 * to the debug module.
 * They run on the clock of the router, so a stopped isle can still be started again
 */

module magia_tile_ctrl
  import magia_tile_pkg::*;
(
  input  logic               clk_i,
  input  logic               rst_ni,
  input  logic               test_mode_i,

  // From the narrow NoC
  input  axi_xbar_slv_req_t  slv_req_i,
  output axi_xbar_slv_rsp_t  slv_rsp_o,
  // To the isle, everything but the registers
  output axi_xbar_slv_req_t  mst_req_o,
  input  axi_xbar_slv_rsp_t  mst_rsp_i,
  // To the debug module
  output tile_axi_lite_req_t dbg_req_o,
  input  tile_axi_lite_rsp_t dbg_rsp_i,

  output logic               clk_gate_o,        // Request to stop the isle
  input  logic               gated_i,           // The isle is stopped

  output logic [31:0]        ctrl_boot_addr_o,
  output logic [31:0]        spatz_boot_addr_o,
  output logic [31:0]        cluster_boot_addr_o,
  output logic               ctrl_fetch_en_o,
  output logic               spatz_fetch_en_o,
  output logic               cluster_fetch_en_o,

  // End of a task, 1-cycle pulses
  input  logic               spatz_done_i,
  input  logic               cluster_done_i
);

  localparam int unsigned RegAddrW = magia_tile_ctrl_reg_pkg::MAGIA_TILE_CTRL_REG_MIN_ADDR_WIDTH;

/*******************************************************/
/**               AXI Demux Beginning                 **/
/*******************************************************/

  // Demux ports: 0 isle, 1 registers and debug module
  axi_xbar_slv_req_t [1:0] demux_req;
  axi_xbar_slv_rsp_t [1:0] demux_rsp;

  axi_demux_simple #(
    .AxiIdWidth  ( AXI_ID_W           ),
    .AtopSupport ( 1'b1               ),
    .axi_req_t   ( axi_xbar_slv_req_t ),
    .axi_resp_t  ( axi_xbar_slv_rsp_t ),
    .NoMstPorts  ( 2                  ),
    .MaxTrans    ( NocMaxTrans        ),
    .AxiLookBits ( AXI_ID_W           ),
    .UniqueIds   ( 1'b0               )
  ) i_axi_demux (
    .clk_i           ( clk_i                                ),
    .rst_ni          ( rst_ni                               ),
    .test_i          ( test_mode_i                          ),
    .slv_req_i       ( slv_req_i                            ),
    .slv_aw_select_i ( is_tile_ctrl_addr(slv_req_i.aw.addr) ),
    .slv_ar_select_i ( is_tile_ctrl_addr(slv_req_i.ar.addr) ),
    .slv_resp_o      ( slv_rsp_o                            ),
    .mst_reqs_o      ( demux_req                            ),
    .mst_resps_i     ( demux_rsp                            )
  );

  assign mst_req_o    = demux_req[0];
  assign demux_rsp[0] = mst_rsp_i;

/*******************************************************/
/**                  AXI Demux End                    **/
/*******************************************************/
/**               Registers Beginning                 **/
/*******************************************************/

  tile_axi_lite_req_t lite_req;
  tile_axi_lite_rsp_t lite_rsp;
  tile_axi_lite_req_t reg_req;
  tile_axi_lite_rsp_t reg_rsp;

  magia_tile_ctrl_reg_pkg::magia_tile_ctrl__in_t  hw_in;
  magia_tile_ctrl_reg_pkg::magia_tile_ctrl__out_t hw_out;

  axi_to_axi_lite #(
    .AxiAddrWidth    ( magia_pkg::ADDR_W   ),
    .AxiDataWidth    ( magia_pkg::DATA_W   ),
    .AxiIdWidth      ( AXI_ID_W            ),
    .AxiUserWidth    ( AXI_U_W             ),
    .AxiMaxWriteTxns ( 1                   ),
    .AxiMaxReadTxns  ( 1                   ),
    .FallThrough     ( 1'b0                ),
    .full_req_t      ( axi_xbar_slv_req_t  ),
    .full_resp_t     ( axi_xbar_slv_rsp_t  ),
    .lite_req_t      ( tile_axi_lite_req_t ),
    .lite_resp_t     ( tile_axi_lite_rsp_t )
  ) i_axi2lite (
    .clk_i      ( clk_i        ),
    .rst_ni     ( rst_ni       ),
    .test_i     ( test_mode_i  ),
    .slv_req_i  ( demux_req[1] ),
    .slv_resp_o ( demux_rsp[1] ),
    .mst_req_o  ( lite_req     ),
    .mst_resp_i ( lite_rsp     )
  );

  axi_lite_demux #(
    .aw_chan_t   ( tile_axi_lite_aw_chan_t ),
    .w_chan_t    ( tile_axi_lite_w_chan_t  ),
    .b_chan_t    ( tile_axi_lite_b_chan_t  ),
    .ar_chan_t   ( tile_axi_lite_ar_chan_t ),
    .r_chan_t    ( tile_axi_lite_r_chan_t  ),
    .axi_req_t   ( tile_axi_lite_req_t     ),
    .axi_resp_t  ( tile_axi_lite_rsp_t     ),
    .NoMstPorts  ( 2                       ),
    .MaxTrans    ( 2                       ),
    .FallThrough ( 1'b0                    )
  ) i_lite_demux (
    .clk_i           ( clk_i                           ),
    .rst_ni          ( rst_ni                          ),
    .test_i          ( test_mode_i                     ),
    .slv_req_i       ( lite_req                        ),
    .slv_aw_select_i ( is_debug_addr(lite_req.aw.addr) ),
    .slv_ar_select_i ( is_debug_addr(lite_req.ar.addr) ),
    .slv_resp_o      ( lite_rsp                        ),
    .mst_reqs_o      ( {dbg_req_o, reg_req}            ),
    .mst_resps_i     ( {dbg_rsp_i, reg_rsp}            )
  );

  // The tile control slot is aligned to the size of the block: the low address bits are the offset
  magia_tile_ctrl_reg i_reg (
    .clk            ( clk_i                          ),
    .arst_n         ( rst_ni                         ),
    .s_axil_awready ( reg_rsp.aw_ready               ),
    .s_axil_awvalid ( reg_req.aw_valid               ),
    .s_axil_awaddr  ( reg_req.aw.addr[RegAddrW-1:0]  ),
    .s_axil_awprot  ( reg_req.aw.prot                ),
    .s_axil_wready  ( reg_rsp.w_ready                ),
    .s_axil_wvalid  ( reg_req.w_valid                ),
    .s_axil_wdata   ( reg_req.w.data                 ),
    .s_axil_wstrb   ( reg_req.w.strb                 ),
    .s_axil_bready  ( reg_req.b_ready                ),
    .s_axil_bvalid  ( reg_rsp.b_valid                ),
    .s_axil_bresp   ( reg_rsp.b.resp                 ),
    .s_axil_arready ( reg_rsp.ar_ready               ),
    .s_axil_arvalid ( reg_req.ar_valid               ),
    .s_axil_araddr  ( reg_req.ar.addr[RegAddrW-1:0]  ),
    .s_axil_arprot  ( reg_req.ar.prot                ),
    .s_axil_rready  ( reg_req.r_ready                ),
    .s_axil_rvalid  ( reg_rsp.r_valid                ),
    .s_axil_rdata   ( reg_rsp.r.data                 ),
    .s_axil_rresp   ( reg_rsp.r.resp                 ),
    .hwif_in        ( hw_in                          ),
    .hwif_out       ( hw_out                         )
  );

  // The written value is in the register one cycle after the write
  logic fetch_en_we_q;

  // A pulse of the isle stays high when the isle stops in that cycle: only its rising edge counts
  logic spatz_done_q;
  logic cluster_done_q;
  logic spatz_done_rise;
  logic cluster_done_rise;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      fetch_en_we_q  <= 1'b0;
      spatz_done_q   <= 1'b0;
      cluster_done_q <= 1'b0;
    end else begin
      fetch_en_we_q  <= hw_out.fetch_en.cc.swmod;
      spatz_done_q   <= spatz_done_i;
      cluster_done_q <= cluster_done_i;
    end
  end

  assign spatz_done_rise   = spatz_done_i & ~spatz_done_q;
  assign cluster_done_rise = cluster_done_i & ~cluster_done_q;

  assign hw_in.clk_gate.gated.next = gated_i;
  assign hw_in.eoc.cc.hwclr        = fetch_en_we_q & hw_out.fetch_en.cc.value;
  assign hw_in.eoc.sc.hwclr        = fetch_en_we_q & hw_out.fetch_en.sc.value;
  assign hw_in.eoc.pc.hwclr        = fetch_en_we_q & hw_out.fetch_en.pc.value;
  assign hw_in.eoc.sc.hwset        = spatz_done_rise;
  assign hw_in.eoc.pc.hwset        = cluster_done_rise;

  assign clk_gate_o          = hw_out.clk_gate.gate.value;
  assign ctrl_boot_addr_o    = hw_out.crt0_cc.addr.value;
  assign spatz_boot_addr_o   = hw_out.crt0_sc.addr.value;
  assign cluster_boot_addr_o = hw_out.crt0_pc.addr.value;
  assign ctrl_fetch_en_o     = hw_out.fetch_en.cc.value;
  assign spatz_fetch_en_o    = hw_out.fetch_en.sc.value;
  assign cluster_fetch_en_o  = hw_out.fetch_en.pc.value;

/*******************************************************/
/**                  Registers End                    **/
/*******************************************************/

endmodule : magia_tile_ctrl
