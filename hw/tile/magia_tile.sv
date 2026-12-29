/*
 * Copyright (C) 2023-2026 ETH Zurich and University of Bologna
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
 *          Luca Balboni <luca.balboni10@studio.unibo.it>
 *
 * MAGIA Tile: MAGIA Isle, FlooNoC network interface and router.
 */

`include "fractal_sync/assign.svh"

module magia_tile
  import magia_tile_pkg::*;
  import magia_pkg::*;
  import floo_pkg::*;
`ifndef TARGET_STANDALONE_TILE
  import magia_noc_pkg::*;
`else
  import floo_axi_nw_mesh_1x2_noc_pkg::*;
`endif
#(
  parameter magia_tile_pkg::magia_tile_cfg_t TileCfg = magia_tile_pkg::MagiaTileDefaultCfg
)(
  input  logic                                    clk_i,
  input  logic                                    rst_ni,
  input  logic                                    test_mode_i,
  input  logic                                    tile_enable_i,

  input  floo_req_t                               noc_south_req_i,
  output floo_rsp_t                               noc_south_rsp_o,
  input  floo_wide_t                              noc_south_wide_i,
  output floo_req_t                               noc_south_req_o,
  input  floo_rsp_t                               noc_south_rsp_i,
  output floo_wide_t                              noc_south_wide_o,

  input  floo_req_t                               noc_east_req_i,
  output floo_rsp_t                               noc_east_rsp_o,
  input  floo_wide_t                              noc_east_wide_i,
  output floo_req_t                               noc_east_req_o,
  input  floo_rsp_t                               noc_east_rsp_i,
  output floo_wide_t                              noc_east_wide_o,

  input  floo_req_t                               noc_north_req_i,
  output floo_rsp_t                               noc_north_rsp_o,
  input  floo_wide_t                              noc_north_wide_i,
  output floo_req_t                               noc_north_req_o,
  input  floo_rsp_t                               noc_north_rsp_i,
  output floo_wide_t                              noc_north_wide_o,

  input  floo_req_t                               noc_west_req_i,
  output floo_rsp_t                               noc_west_rsp_o,
  input  floo_wide_t                              noc_west_wide_i,
  output floo_req_t                               noc_west_req_o,
  input  floo_rsp_t                               noc_west_rsp_i,
  output floo_wide_t                              noc_west_wide_o,

  // Mesh coordinates of the router
  input  logic [31:0]                             x_id_i,
  input  logic [31:0]                             y_id_i,

`ifdef MAGIA_FSYNC
  output magia_tile_pkg::ht_tile_fsync_req_t      ht_fsync_req_o,
  input  magia_tile_pkg::ht_tile_fsync_rsp_t      ht_fsync_rsp_i,
  output magia_tile_pkg::hn_tile_fsync_req_t      hn_fsync_req_o,
  input  magia_tile_pkg::hn_tile_fsync_rsp_t      hn_fsync_rsp_i,
  output magia_tile_pkg::vt_tile_fsync_req_t      vt_fsync_req_o,
  input  magia_tile_pkg::vt_tile_fsync_rsp_t      vt_fsync_rsp_i,
  output magia_tile_pkg::vn_tile_fsync_req_t      vn_fsync_req_o,
  input  magia_tile_pkg::vn_tile_fsync_rsp_t      vn_fsync_rsp_i,
`endif

  input  logic                                    scan_cg_en_i,

  input  logic[31:0]                              boot_addr_i,
  input  logic[31:0]                              mtvec_addr_i,
  input  logic[31:0]                              dm_halt_addr_i,
  input  logic[31:0]                              dm_exception_addr_i,
  input  logic[31:0]                              mhartid_i,
  input  logic[ 3:0]                              mimpid_patch_i,

  output logic[63:0]                              mcycle_o,
  input  logic[63:0]                              time_i,

  input  logic[magia_pkg::N_IRQ-1:0]              irq_i,

  input  logic                                    debug_req_i,  // Control core, through its Event Unit
  output logic                                    debug_havereset_o,
  output logic                                    debug_running_o,
  output logic                                    debug_halted_o,
  output logic                                    debug_pc_valid_o,
  output logic[31:0]                              debug_pc_o,

  // JTAG of the debug module
  input  logic                                    jtag_tck_i,
  input  logic                                    jtag_tms_i,
  input  logic                                    jtag_trst_ni,
  input  logic                                    jtag_td_i,
  output logic                                    jtag_td_o,

  input  logic                                    fetch_enable_i,
  output logic                                    core_sleep_o,
  input  logic                                    wu_wfe_i
`ifdef VERILATOR
  , output magia_tile_observe_t                   observe_o
`endif
);

/*******************************************************/
/**                FractalSync Beginning              **/
/*******************************************************/

`ifdef MAGIA_FSYNC
  // The isle drives FractalSync interfaces, the tile boundary carries structs
  fractal_sync_if #(.AGGR_WIDTH(magia_tile_pkg::FSYNC_AGGR_W),     .LVL_WIDTH(magia_tile_pkg::FSYNC_LVL_W),     .ID_WIDTH(magia_tile_pkg::FSYNC_ID_W))     ht_fsync_if();
  fractal_sync_if #(.AGGR_WIDTH(magia_tile_pkg::FSYNC_NBR_AGGR_W), .LVL_WIDTH(magia_tile_pkg::FSYNC_NBR_LVL_W), .ID_WIDTH(magia_tile_pkg::FSYNC_NBR_ID_W)) hn_fsync_if();
  fractal_sync_if #(.AGGR_WIDTH(magia_tile_pkg::FSYNC_AGGR_W),     .LVL_WIDTH(magia_tile_pkg::FSYNC_LVL_W),     .ID_WIDTH(magia_tile_pkg::FSYNC_ID_W))     vt_fsync_if();
  fractal_sync_if #(.AGGR_WIDTH(magia_tile_pkg::FSYNC_NBR_AGGR_W), .LVL_WIDTH(magia_tile_pkg::FSYNC_NBR_LVL_W), .ID_WIDTH(magia_tile_pkg::FSYNC_NBR_ID_W)) vn_fsync_if();

  `FSYNC_ASSIGN_I2S_REQ_SIG(ht_fsync_if, ht_fsync_req_o.sig)
  `FSYNC_ASSIGN_S2I_RSP(ht_fsync_rsp_i, ht_fsync_if)
  `FSYNC_ASSIGN_I2S_REQ_SIG(hn_fsync_if, hn_fsync_req_o.sig)
  `FSYNC_ASSIGN_S2I_RSP(hn_fsync_rsp_i, hn_fsync_if)
  `FSYNC_ASSIGN_I2S_REQ_SIG(vt_fsync_if, vt_fsync_req_o.sig)
  `FSYNC_ASSIGN_S2I_RSP(vt_fsync_rsp_i, vt_fsync_if)
  `FSYNC_ASSIGN_I2S_REQ_SIG(vn_fsync_if, vn_fsync_req_o.sig)
  `FSYNC_ASSIGN_S2I_RSP(vn_fsync_rsp_i, vn_fsync_if)
`endif

/*******************************************************/
/**                  FractalSync End                  **/
/*******************************************************/
/**                MAGIA Isle Beginning               **/
/*******************************************************/

  magia_pkg::axi_xbar_mst_req_t      isle_narrow_mst_req;
  magia_pkg::axi_xbar_mst_rsp_t      isle_narrow_mst_rsp;
  magia_tile_pkg::axi_xbar_slv_req_t isle_narrow_slv_req;
  magia_tile_pkg::axi_xbar_slv_rsp_t isle_narrow_slv_rsp;
  magia_tile_pkg::idma_axi_req_t     isle_wide_mst_req;
  magia_tile_pkg::idma_axi_rsp_t     isle_wide_mst_rsp;
  magia_tile_pkg::idma_axi_req_t     isle_wide_slv_req;
  magia_tile_pkg::idma_axi_rsp_t     isle_wide_slv_rsp;

  // Entry points of the debug module, in the own mesh window
  logic[31:0] tile_base;
  logic[31:0] isle_dm_halt_addr;
  logic[31:0] isle_dm_exception_addr;

  assign tile_base              = magia_tile_pkg::TILE_WINDOW_BASE + mhartid_i*magia_tile_pkg::L1_TILE_OFFSET;
  assign isle_dm_halt_addr      = tile_base + magia_tile_pkg::DM_HALT_OFFSET;
  assign isle_dm_exception_addr = tile_base + magia_tile_pkg::DM_EXCEPTION_OFFSET;

  // Boot and clock from the global registers of the tile, next to the pins of the testbench or of the host
  logic       isle_clk_en;
  logic[31:0] isle_boot_addr;
  logic       isle_fetch_enable;
  logic[31:0] ctrl_boot_addr;
  logic[31:0] spatz_boot_addr;
  logic[31:0] cluster_boot_addr;
  logic       ctrl_fetch_en;
  logic       spatz_fetch_en;
  logic       cluster_fetch_en;
  logic       spatz_done;
  logic       cluster_done;
  logic       cluster_started;

  // Cluster cores of this tile, 0 without a cluster
  localparam int unsigned NClusterCores = TileCfg.EnCluster ? TileCfg.Cluster.NumCores : 0;

  logic                                                                         isle_debug_req;
  logic                                                                         dm_ctrl_debug_req;
  logic[((NClusterCores > 0) ? NClusterCores : 1)-1:0]                          dm_cluster_debug_req;
  logic[((TileCfg.Cluster.NumCores > 0) ? TileCfg.Cluster.NumCores : 1)-1:0]    cluster_debug_req;

  assign isle_debug_req    = debug_req_i | dm_ctrl_debug_req;
  assign cluster_debug_req = $bits(cluster_debug_req)'(dm_cluster_debug_req);

  assign isle_boot_addr    = ctrl_fetch_en ? ctrl_boot_addr : boot_addr_i;
  assign isle_fetch_enable = fetch_enable_i | ctrl_fetch_en;

  magia_isle #(
    .TileCfg ( TileCfg )
  ) i_magia_isle (
    .clk_i                                    ,
    .rst_ni                                   ,
    .test_mode_i                              ,
    .tile_enable_i        ( tile_enable_i & isle_clk_en ),

    .axi_narrow_mst_req_o ( isle_narrow_mst_req ),
    .axi_narrow_mst_rsp_i ( isle_narrow_mst_rsp ),
    .axi_narrow_slv_req_i ( isle_narrow_slv_req ),
    .axi_narrow_slv_rsp_o ( isle_narrow_slv_rsp ),
    .axi_wide_mst_req_o   ( isle_wide_mst_req   ),
    .axi_wide_mst_rsp_i   ( isle_wide_mst_rsp   ),
    .axi_wide_slv_req_i   ( isle_wide_slv_req   ),
    .axi_wide_slv_rsp_o   ( isle_wide_slv_rsp   ),

`ifdef MAGIA_FSYNC
    .ht_fsync_if_o        ( ht_fsync_if         ),
    .hn_fsync_if_o        ( hn_fsync_if         ),
    .vt_fsync_if_o        ( vt_fsync_if         ),
    .vn_fsync_if_o        ( vn_fsync_if         ),
`endif

    .mhartid_i                                ,
    .boot_addr_i          ( isle_boot_addr      ),
    .mcycle_o                                 ,
    // No external interrupt controller in the mesh
    .eu_irq_req_o         (                     ),
    .eu_irq_id_o          (                     ),
    .eu_irq_ack_i         ( 1'b0                ),
    .eu_irq_ack_id_i      ( '0                  ),
    .debug_req_i          ( isle_debug_req      ),
    .debug_havereset_o                        ,
    .debug_running_o                          ,
    .debug_halted_o                           ,
    .debug_pc_valid_o                         ,
    .debug_pc_o                               ,
    .fetch_enable_i       ( isle_fetch_enable   ),
    .core_sleep_o                             ,
    .spatz_fetch_en_i     ( spatz_fetch_en      ),
    .spatz_boot_addr_i    ( spatz_boot_addr     ),
    .cluster_fetch_en_i   ( cluster_fetch_en    ),
    .cluster_boot_addr_i  ( cluster_boot_addr   ),
    .cluster_debug_req_i  ( cluster_debug_req   ),
    .spatz_done_o         ( spatz_done          ),
    .cluster_done_o       ( cluster_done        ),
    .cluster_started_o    ( cluster_started     ),
    .dm_halt_addr_i       ( isle_dm_halt_addr      ),
    .dm_exception_addr_i  ( isle_dm_exception_addr )
`ifdef VERILATOR
    , .observe_o
`endif
  );

/*******************************************************/
/**                   MAGIA Isle End                  **/
/*******************************************************/
/**             NoC Clock Gating Beginning            **/
/*******************************************************/

  // The clock gate of the tile control stops only the isle
  logic noc_clk_en;
  logic noc_clk;

  always_ff @(posedge clk_i or negedge rst_ni) begin: noc_clk_en_ff
    if (!rst_ni) begin
      noc_clk_en <= 1'b0;
    end else begin
      noc_clk_en <= tile_enable_i;
    end
  end

  tc_clk_gating noc_clock_gating (
    .clk_i                    ,
    .en_i      ( noc_clk_en  ),
    .test_en_i ( test_mode_i ),
    .clk_o     ( noc_clk     )
  );

`ifdef MAGIA_FSYNC
  // A request of the isle stays high when the isle stops in that cycle: only its rising edge counts
  logic[3:0] fsync_req_d;
  logic[3:0] fsync_req_q;

  assign fsync_req_d = {vn_fsync_if.sync, vt_fsync_if.sync, hn_fsync_if.sync, ht_fsync_if.sync};

  always_ff @(posedge noc_clk or negedge rst_ni) begin: fsync_req_ff
    if (!rst_ni) begin
      fsync_req_q <= '0;
    end else begin
      fsync_req_q <= fsync_req_d;
    end
  end

  assign {vn_fsync_req_o.sync, vt_fsync_req_o.sync, hn_fsync_req_o.sync, ht_fsync_req_o.sync} =
    fsync_req_d & ~fsync_req_q;
`endif

/*******************************************************/
/**                NoC Clock Gating End               **/
/*******************************************************/
/**               Tile Control Beginning              **/
/*******************************************************/

  magia_pkg::axi_xbar_mst_req_t      noc_narrow_mst_req;
  magia_pkg::axi_xbar_mst_rsp_t      noc_narrow_mst_rsp;
  magia_tile_pkg::axi_xbar_slv_req_t noc_narrow_slv_req;
  magia_tile_pkg::axi_xbar_slv_rsp_t noc_narrow_slv_rsp;
  magia_tile_pkg::axi_xbar_slv_req_t demux_narrow_slv_req;
  magia_tile_pkg::axi_xbar_slv_rsp_t demux_narrow_slv_rsp;
  magia_tile_pkg::idma_axi_req_t     noc_wide_mst_req;
  magia_tile_pkg::idma_axi_rsp_t     noc_wide_mst_rsp;
  magia_tile_pkg::idma_axi_req_t     noc_wide_slv_req;
  magia_tile_pkg::idma_axi_rsp_t     noc_wide_slv_rsp;

  magia_tile_pkg::tile_axi_lite_req_t debug_req;
  magia_tile_pkg::tile_axi_lite_rsp_t debug_rsp;

  logic isle_gate;
  logic isle_isolated;
  logic isle_gated;

  assign isle_gated  = isle_gate & isle_isolated;
  assign isle_clk_en = ~isle_gated;

  magia_tile_ctrl i_tile_ctrl (
    .clk_i               ( noc_clk              ),
    .rst_ni              ( rst_ni               ),
    .test_mode_i         ( test_mode_i          ),
    .slv_req_i           ( noc_narrow_slv_req   ),
    .slv_rsp_o           ( noc_narrow_slv_rsp   ),
    .mst_req_o           ( demux_narrow_slv_req ),
    .mst_rsp_i           ( demux_narrow_slv_rsp ),
    .dbg_req_o           ( debug_req            ),
    .dbg_rsp_i           ( debug_rsp            ),
    .clk_gate_o          ( isle_gate            ),
    .gated_i             ( isle_gated           ),
    .ctrl_boot_addr_o    ( ctrl_boot_addr       ),
    .spatz_boot_addr_o   ( spatz_boot_addr      ),
    .cluster_boot_addr_o ( cluster_boot_addr    ),
    .ctrl_fetch_en_o     ( ctrl_fetch_en        ),
    .spatz_fetch_en_o    ( spatz_fetch_en       ),
    .cluster_fetch_en_o  ( cluster_fetch_en     ),
    .spatz_done_i        ( spatz_done           ),
    .cluster_done_i      ( cluster_done         )
  );

  magia_debug #(
    .NClusterCores ( NClusterCores )
  ) i_debug (
    .clk_i               ( noc_clk              ),
    .rst_ni              ( rst_ni               ),
    .test_mode_i         ( test_mode_i          ),
    .mhartid_i           ( mhartid_i            ),
    .unavailable_i       ( isle_gated           ),
    .ctrl_started_i      ( isle_fetch_enable    ),
    .cluster_started_i   ( cluster_started      ),
    .slv_req_i           ( debug_req            ),
    .slv_rsp_o           ( debug_rsp            ),
    .ctrl_debug_req_o    ( dm_ctrl_debug_req    ),
    .cluster_debug_req_o ( dm_cluster_debug_req ),
    .jtag_tck_i          ( jtag_tck_i           ),
    .jtag_tms_i          ( jtag_tms_i           ),
    .jtag_trst_ni        ( jtag_trst_ni         ),
    .jtag_td_i           ( jtag_td_i            ),
    .jtag_td_o           ( jtag_td_o            )
  );

  magia_isle_isolate i_isle_isolate (
    .clk_i                 ( noc_clk              ),
    .rst_ni                ( rst_ni               ),
    .isolate_i             ( isle_gate            ),
    .isolated_o            ( isle_isolated        ),
    .isle_narrow_mst_req_i ( isle_narrow_mst_req  ),
    .isle_narrow_mst_rsp_o ( isle_narrow_mst_rsp  ),
    .noc_narrow_mst_req_o  ( noc_narrow_mst_req   ),
    .noc_narrow_mst_rsp_i  ( noc_narrow_mst_rsp   ),
    .noc_narrow_slv_req_i  ( demux_narrow_slv_req ),
    .noc_narrow_slv_rsp_o  ( demux_narrow_slv_rsp ),
    .isle_narrow_slv_req_o ( isle_narrow_slv_req  ),
    .isle_narrow_slv_rsp_i ( isle_narrow_slv_rsp  ),
    .isle_wide_mst_req_i   ( isle_wide_mst_req    ),
    .isle_wide_mst_rsp_o   ( isle_wide_mst_rsp    ),
    .noc_wide_mst_req_o    ( noc_wide_mst_req     ),
    .noc_wide_mst_rsp_i    ( noc_wide_mst_rsp     ),
    .noc_wide_slv_req_i    ( noc_wide_slv_req     ),
    .noc_wide_slv_rsp_o    ( noc_wide_slv_rsp     ),
    .isle_wide_slv_req_o   ( isle_wide_slv_req    ),
    .isle_wide_slv_rsp_i   ( isle_wide_slv_rsp    )
  );

/*******************************************************/
/**                  Tile Control End                 **/
/*******************************************************/
/**             Network Interface Beginning           **/
/*******************************************************/

  id_t floo_id;

  assign floo_id = '{x: ($bits(floo_id.x))'(x_id_i), y: ($bits(floo_id.y))'(y_id_i), port_id: '0};

  // Router port 4 is the local port
  floo_req_t  [4:0] floo_router_req_in;
  floo_rsp_t  [4:0] floo_router_rsp_in;
  floo_wide_t [4:0] floo_router_wide_in;
  floo_req_t  [4:0] floo_router_req_out;
  floo_rsp_t  [4:0] floo_router_rsp_out;
  floo_wide_t [4:0] floo_router_wide_out;

  floo_nw_chimney #(
    .AxiCfgN              ( AxiCfgN                                  ),
    .AxiCfgW              ( AxiCfgW                                  ),
    .ChimneyCfgN          ( set_ports(ChimneyDefaultCfg, 1'b1, 1'b1) ),
    .ChimneyCfgW          ( set_ports(ChimneyDefaultCfg, 1'b1, 1'b1) ),
    .RouteCfg             ( RouteCfg                                 ),
    .id_t                 ( id_t                                     ),
    .rob_idx_t            ( rob_idx_t                                ),
    .hdr_t                ( hdr_t                                    ),
`ifndef TARGET_STANDALONE_TILE
    .sam_rule_t           ( collective_sam_rule_t                    ),
    .sam_idx_t            ( collective_idx_t                         ),
    .mask_sel_t           ( collective_mask_sel_t                    ),
    .Sam                  ( CollectiveSam                            ),
`else
    .sam_rule_t           ( sam_rule_t                               ),
    .Sam                  ( Sam                                      ),
`endif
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
  ) i_magia_tile_ni (
    .clk_i                ( noc_clk                 ),
    .rst_ni               ( rst_ni                  ),
    .test_enable_i        ( test_mode_i             ),
    .sram_cfg_i           ( '0                      ),
    .axi_narrow_in_req_i  ( noc_narrow_mst_req      ),
    .axi_narrow_in_rsp_o  ( noc_narrow_mst_rsp      ),
    .axi_narrow_out_req_o ( noc_narrow_slv_req      ),
    .axi_narrow_out_rsp_i ( noc_narrow_slv_rsp      ),
    .axi_wide_in_req_i    ( noc_wide_mst_req        ),
    .axi_wide_in_rsp_o    ( noc_wide_mst_rsp        ),
    .axi_wide_out_req_o   ( noc_wide_slv_req        ),
    .axi_wide_out_rsp_i   ( noc_wide_slv_rsp        ),
    .id_i                 ( floo_id                 ),
    .route_table_i        ( '0                      ),
    .floo_req_o           ( floo_router_req_in[4]   ),
    .floo_rsp_i           ( floo_router_rsp_out[4]  ),
    .floo_wide_o          ( floo_router_wide_in[4]  ),
    .floo_req_i           ( floo_router_req_out[4]  ),
    .floo_rsp_o           ( floo_router_rsp_in[4]   ),
    .floo_wide_i          ( floo_router_wide_out[4] )
  );

/*******************************************************/
/**                Network Interface End              **/
/*******************************************************/
/**                  Router Beginning                 **/
/*******************************************************/

  // Narrow reductions run on a local ALU, wide ones are not offloaded
  red_wide_req_t   offload_wide_req;
  red_wide_rsp_t   offload_wide_rsp;
  red_narrow_req_t offload_narrow_req;
  red_narrow_rsp_t offload_narrow_rsp;
  logic[63:0]      narrow_alu_result;

  assign offload_wide_rsp = '0;

  floo_reduction_alu i_narrow_floo_alu (
    .clk_i            ( noc_clk                                        ),
    .rst_ni           ( rst_ni                                         ),
    .flush_i          ( 1'b0                                           ),
    .alu_req_op1_i    ( {{32{1'b0}}, offload_narrow_req.req.operand1} ),
    .alu_req_op2_i    ( {{32{1'b0}}, offload_narrow_req.req.operand2} ),
    .alu_req_type_i   ( offload_narrow_req.req.op                      ),
    .alu_req_valid_i  ( offload_narrow_req.valid                       ),
    .alu_req_ready_o  ( offload_narrow_rsp.ready                       ),
    .alu_resp_data_o  ( narrow_alu_result                              ),
    .alu_resp_valid_o ( offload_narrow_rsp.valid                       ),
    .alu_resp_ready_i ( offload_narrow_req.ready                       )
  );

  assign offload_narrow_rsp.rsp.result = narrow_alu_result[31:0];

  floo_nw_router #(
    .AxiCfgN          ( AxiCfgN                ),
    .AxiCfgW          ( AxiCfgW                ),
    .RouteAlgo        ( XYRouting              ),
    .NumRoutes        ( 5                      ),
    .NumInputs        ( 5                      ),
    .NumOutputs       ( 5                      ),
    .InFifoDepth      ( 2                      ),
    .OutFifoDepth     ( 2                      ),
    .NoLoopback       ( 1'b0                   ),
    .CollectiveCfg    ( RouteCfg.CollectiveCfg ),
    .id_t             ( id_t                   ),
    .hdr_t            ( hdr_t                  ),
    .floo_req_t       ( floo_req_t             ),
    .floo_rsp_t       ( floo_rsp_t             ),
    .floo_wide_t      ( floo_wide_t            ),
    .red_wide_req_t   ( red_wide_req_t         ),
    .red_wide_rsp_t   ( red_wide_rsp_t         ),
    .red_narrow_req_t ( red_narrow_req_t       ),
    .red_narrow_rsp_t ( red_narrow_rsp_t       )
  ) i_magia_tile_router (
    .clk_i                ( noc_clk              ),
    .rst_ni               ( rst_ni               ),
    .test_enable_i        ( test_mode_i          ),
    .id_i                 ( floo_id              ),
    .id_route_map_i       ( '0                   ),
    .floo_req_i           ( floo_router_req_in   ),
    .floo_rsp_o           ( floo_router_rsp_out  ),
    .floo_req_o           ( floo_router_req_out  ),
    .floo_rsp_i           ( floo_router_rsp_in   ),
    .floo_wide_i          ( floo_router_wide_in  ),
    .floo_wide_o          ( floo_router_wide_out ),
    .offload_wide_req_o   ( offload_wide_req     ),
    .offload_wide_rsp_i   ( offload_wide_rsp     ),
    .offload_narrow_req_o ( offload_narrow_req   ),
    .offload_narrow_rsp_i ( offload_narrow_rsp   )
  );

  // Router ports: 0 south, 1 east, 2 north, 3 west
  assign noc_south_req_o        = floo_router_req_out[0];
  assign floo_router_rsp_in[0]  = noc_south_rsp_i;
  assign noc_south_wide_o       = floo_router_wide_out[0];
  assign floo_router_req_in[0]  = noc_south_req_i;
  assign noc_south_rsp_o        = floo_router_rsp_out[0];
  assign floo_router_wide_in[0] = noc_south_wide_i;

  assign noc_east_req_o         = floo_router_req_out[1];
  assign floo_router_rsp_in[1]  = noc_east_rsp_i;
  assign noc_east_wide_o        = floo_router_wide_out[1];
  assign floo_router_req_in[1]  = noc_east_req_i;
  assign noc_east_rsp_o         = floo_router_rsp_out[1];
  assign floo_router_wide_in[1] = noc_east_wide_i;

  assign noc_north_req_o        = floo_router_req_out[2];
  assign floo_router_rsp_in[2]  = noc_north_rsp_i;
  assign noc_north_wide_o       = floo_router_wide_out[2];
  assign floo_router_req_in[2]  = noc_north_req_i;
  assign noc_north_rsp_o        = floo_router_rsp_out[2];
  assign floo_router_wide_in[2] = noc_north_wide_i;

  assign noc_west_req_o         = floo_router_req_out[3];
  assign floo_router_rsp_in[3]  = noc_west_rsp_i;
  assign noc_west_wide_o        = floo_router_wide_out[3];
  assign floo_router_req_in[3]  = noc_west_req_i;
  assign noc_west_rsp_o         = floo_router_rsp_out[3];
  assign floo_router_wide_in[3] = noc_west_wide_i;

/*******************************************************/
/**                     Router End                    **/
/*******************************************************/

endmodule: magia_tile
