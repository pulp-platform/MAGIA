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
 * RISC-V debug module of the tile (riscv-dbg), driven through JTAG, for the control core and the cluster cores.
 * Hart 0 is the control core, hart 4 + n the cluster core n; Spatz has a fixed debug address and is not a hart.
 * It runs on the clock of the router, like the other global registers of the tile
 */

`include "register_interface/typedef.svh"

module magia_debug
  import magia_tile_pkg::*;
#(
  parameter int unsigned NClusterCores = 0,                  // 0: no cluster
  parameter int unsigned HartIdBase    = 0,
  parameter int unsigned InstanceCount = magia_pkg::N_TILES,
  parameter int unsigned ClusterReqW   = (NClusterCores > 0) ? NClusterCores : 1
)(
  input  logic                   clk_i,
  input  logic                   rst_ni,
  input  logic                   test_mode_i,

  input  logic [31:0]            mhartid_i,      // Tile id
  input  logic                   unavailable_i,  // The isle is stopped
  // Fetch enables: a core that never started is not available, and a request would stay pending in it
  input  logic                   ctrl_started_i,
  input  logic                   cluster_started_i,

  // Memory of the debug module: ROM, program buffer and flags of the harts
  input  tile_axi_lite_req_t     slv_req_i,
  output tile_axi_lite_rsp_t     slv_rsp_o,

  output logic                   ctrl_debug_req_o,
  output logic [ClusterReqW-1:0] cluster_debug_req_o,

  input  logic                   jtag_tck_i,
  input  logic                   jtag_tms_i,
  input  logic                   jtag_trst_ni,
  input  logic                   jtag_td_i,
  output logic                   jtag_td_o
);

/*******************************************************/
/**                  Harts Beginning                  **/
/*******************************************************/

  // The debug ROM indexes a 1 KiB table of byte flags with mhartid
  localparam int unsigned FlagsW         = 10;
  localparam int unsigned ClusterHartId  = HartIdBase + 2*InstanceCount;  // First cluster core of tile 0
  localparam int unsigned ClusterDmHart  = 4;                             // Keeps the byte lane of the flags
  localparam bit          DebugCluster   = (NClusterCores > 0) && (NClusterCores % 4 == 0) &&
                                           (ClusterHartId % 4 == 0) &&
                                           (ClusterHartId + InstanceCount*NClusterCores <= 2**FlagsW);
  localparam int unsigned NrHarts        = DebugCluster ? ClusterDmHart + NClusterCores : 1;

  localparam logic [NrHarts-1:0] SelectableHarts =
    DebugCluster ? NrHarts'({{ClusterReqW{1'b1}}, 4'b0001}) : NrHarts'(1);

  logic [NrHarts-1:0]          debug_req;
  dm::hartinfo_t [NrHarts-1:0] hartinfo;

  assign hartinfo         = {NrHarts{dm::hartinfo_t'{zero1:      '0,
                                                    nscratch:   4'd2,
                                                    zero0:      '0,
                                                    dataaccess: 1'b0,
                                                    datasize:   '0,
                                                    dataaddr:   '0}}};

  // The fetch enable is sticky in the cores
  logic               ctrl_started_d;
  logic               ctrl_started_q;
  logic [NrHarts-1:0] started;

  assign ctrl_started_d = ctrl_started_q | (ctrl_started_i & ~unavailable_i);

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      ctrl_started_q <= 1'b0;
    end else begin
      ctrl_started_q <= ctrl_started_d;
    end
  end

  always_comb begin
    started    = {NrHarts{cluster_started_i}} & SelectableHarts;
    started[0] = ctrl_started_q;
  end

  assign ctrl_debug_req_o = debug_req[0] & started[0];

  if (DebugCluster) begin: gen_cluster_req
    assign cluster_debug_req_o = debug_req[ClusterDmHart +: NClusterCores] & {NClusterCores{cluster_started_i}};
  end else begin: gen_no_cluster_req
    assign cluster_debug_req_o = '0;
  end

/*******************************************************/
/**                     Harts End                     **/
/*******************************************************/
/**                Memory Port Beginning              **/
/*******************************************************/

  typedef logic [magia_pkg::ADDR_W-1:0] reg_addr_t;
  typedef logic [magia_pkg::DATA_W-1:0] reg_data_t;
  typedef logic [magia_pkg::STRB_W-1:0] reg_strb_t;

  `REG_BUS_TYPEDEF_ALL(dbg_reg, reg_addr_t, reg_data_t, reg_strb_t)

  dbg_reg_req_t reg_req;
  dbg_reg_rsp_t reg_rsp;

  axi_lite_to_reg #(
    .ADDR_WIDTH     ( magia_pkg::ADDR_W   ),
    .DATA_WIDTH     ( magia_pkg::DATA_W   ),
    .BUFFER_DEPTH   ( 1                   ),
    .DECOUPLE_W     ( 1'b1                ),
    .axi_lite_req_t ( tile_axi_lite_req_t ),
    .axi_lite_rsp_t ( tile_axi_lite_rsp_t ),
    .reg_req_t      ( dbg_reg_req_t       ),
    .reg_rsp_t      ( dbg_reg_rsp_t       )
  ) i_lite2reg (
    .clk_i          ( clk_i     ),
    .rst_ni         ( rst_ni    ),
    .axi_lite_req_i ( slv_req_i ),
    .axi_lite_rsp_o ( slv_rsp_o ),
    .reg_req_o      ( reg_req   ),
    .reg_rsp_i      ( reg_rsp   )
  );

  // The debug module answers one cycle after the request
  logic dm_req;
  logic dm_rvalid_q;

  assign dm_req = reg_req.valid & ~dm_rvalid_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      dm_rvalid_q <= 1'b0;
    end else begin
      dm_rvalid_q <= dm_req;
    end
  end

  // Flags, HALTED and RESUMING carry mhartid: here it becomes the hart number of the debug module
  logic [11:0]       reg_offset;
  logic              flags_read;
  logic              hart_write;
  logic [FlagsW-1:0] hart_id;
  logic [FlagsW-1:0] cluster_core;
  logic              is_cluster;
  logic [FlagsW-1:0] dm_hart;

  assign reg_offset   = {reg_req.addr[11:2], 2'b00};
  assign flags_read   = ~reg_req.write & (reg_offset[11:FlagsW] == 2'b01);
  assign hart_write   = reg_req.write & ((reg_offset == 12'h100) | (reg_offset == 12'h110));
  assign hart_id      = flags_read ? reg_offset[FlagsW-1:0] : reg_req.wdata[FlagsW-1:0];
  assign cluster_core = hart_id - FlagsW'(ClusterHartId + mhartid_i*NClusterCores);
  assign is_cluster   = DebugCluster & (cluster_core < FlagsW'(NClusterCores));
  assign dm_hart      = is_cluster ? FlagsW'(ClusterDmHart) + cluster_core : '0;

  logic [31:0] dm_addr;
  logic [31:0] dm_wdata;
  logic [31:0] dm_rdata;

  assign dm_addr  = {20'h0, flags_read ? {2'b01, dm_hart} : reg_offset};
  assign dm_wdata = hart_write ? 32'(dm_hart) : (reg_req.write ? reg_req.wdata : '0);

  // The control core reads its flag in the lane given by mhartid, the debug module holds it in lane 0
  assign reg_rsp.rdata = (flags_read & ~is_cluster) ? {4{dm_rdata[7:0]}} : dm_rdata;
  assign reg_rsp.ready = dm_rvalid_q;
  assign reg_rsp.error = 1'b0;

/*******************************************************/
/**                  Memory Port End                  **/
/*******************************************************/
/**               Debug Module Beginning              **/
/*******************************************************/

  dm::dmi_req_t  dmi_req;
  dm::dmi_resp_t dmi_rsp;
  logic          dmi_rst_n;
  logic          dmi_req_valid;
  logic          dmi_req_ready;
  logic          dmi_rsp_valid;
  logic          dmi_rsp_ready;

  // No system bus access: it ends with an error, memory is reached through a halted core
  logic sba_req;
  logic sba_rvalid_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      sba_rvalid_q <= 1'b0;
    end else begin
      sba_rvalid_q <= sba_req;
    end
  end

  dm_top #(
    .NrHarts         ( NrHarts            ),
    .BusWidth        ( magia_pkg::DATA_W  ),
    .DmBaseAddress   ( 32'(DEBUG_OFFSET)  ),
    .SelectableHarts ( SelectableHarts    )
  ) i_dm_top (
    .clk_i                ( clk_i                    ),
    .rst_ni               ( rst_ni                   ),
    .testmode_i           ( test_mode_i              ),
    .ndmreset_o           (                          ),
    .dmactive_o           (                          ),
    .debug_req_o          ( debug_req                ),
    .unavailable_i        ( {NrHarts{unavailable_i}} | ~started ),
    .hartinfo_i           ( hartinfo                 ),
    .slave_req_i          ( dm_req                   ),
    .slave_we_i           ( reg_req.write            ),
    .slave_addr_i         ( dm_addr                  ),
    .slave_be_i           ( reg_req.wstrb            ),
    .slave_wdata_i        ( dm_wdata                 ),
    .slave_rdata_o        ( dm_rdata                 ),
    .master_req_o         ( sba_req                  ),
    .master_add_o         (                          ),
    .master_we_o          (                          ),
    .master_wdata_o       (                          ),
    .master_be_o          (                          ),
    .master_gnt_i         ( sba_req                  ),
    .master_r_valid_i     ( sba_rvalid_q             ),
    .master_r_err_i       ( 1'b1                     ),
    .master_r_other_err_i ( 1'b0                     ),
    .master_r_rdata_i     ( '0                       ),
    .dmi_rst_ni           ( dmi_rst_n                ),
    .dmi_req_valid_i      ( dmi_req_valid            ),
    .dmi_req_ready_o      ( dmi_req_ready            ),
    .dmi_req_i            ( dmi_req                  ),
    .dmi_resp_valid_o     ( dmi_rsp_valid            ),
    .dmi_resp_ready_i     ( dmi_rsp_ready            ),
    .dmi_resp_o           ( dmi_rsp                  )
  );

  // The output enable is not used: the TAPs are chained inside the mesh
  dmi_jtag i_dmi_jtag (
    .clk_i            ( clk_i         ),
    .rst_ni           ( rst_ni        ),
    .testmode_i       ( test_mode_i   ),
    .dmi_rst_no       ( dmi_rst_n     ),
    .dmi_req_o        ( dmi_req       ),
    .dmi_req_valid_o  ( dmi_req_valid ),
    .dmi_req_ready_i  ( dmi_req_ready ),
    .dmi_resp_i       ( dmi_rsp       ),
    .dmi_resp_ready_o ( dmi_rsp_ready ),
    .dmi_resp_valid_i ( dmi_rsp_valid ),
    .tck_i            ( jtag_tck_i    ),
    .tms_i            ( jtag_tms_i    ),
    .trst_ni          ( jtag_trst_ni  ),
    .td_i             ( jtag_td_i     ),
    .td_o             ( jtag_td_o     ),
    .tdo_oe_o         (               )
  );

/*******************************************************/
/**                  Debug Module End                 **/
/*******************************************************/

endmodule : magia_debug
