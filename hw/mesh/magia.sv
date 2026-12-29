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
 * MAGIA
 */

module magia 
  import magia_pkg::*;
  import magia_tile_pkg::*;
  import magia_noc_pkg::*;
#(
  parameter int unsigned N_TILES_Y         = magia_pkg::N_TILES_Y,          // Number of Tile rowns
  parameter int unsigned N_TILES_X         = magia_pkg::N_TILES_X,          // Number of Tile columns
  parameter int unsigned N_TILES           = magia_pkg::N_TILES,            // Number of Tiles in the Mesh
  // By Default is used the Homogeneous Mesh
  parameter magia_pkg::magia_tile_cfg_t [N_TILES-1:0] TILE_CFGS = magia_pkg::HOMO_TILE_CFGS
)(
  input  logic                                  clk_i,
  input  logic                                  rst_ni,
  input  logic                                  test_mode_i,
  input  logic                                  tile_enable_i,

  input  logic                                  scan_cg_en_i,

  input  logic[31:0]                            boot_addr_i,
  input  logic[31:0]                            mtvec_addr_i,
  input  logic[31:0]                            dm_halt_addr_i,
  input  logic[31:0]                            dm_exception_addr_i,
  input  logic[ 3:0]                            mimpid_patch_i,

  output logic[63:0]                            mcycle_o[N_TILES],
  input  logic[63:0]                            time_i,

  input  logic[magia_pkg::N_IRQ-1:0]            irq_i[N_TILES],

  input  logic                                  debug_req_i,
  output logic                                  debug_havereset_o[N_TILES],
  output logic                                  debug_running_o[N_TILES],
  output logic                                  debug_halted_o[N_TILES],
  output logic                                  debug_pc_valid_o[N_TILES],
  output logic[31:0]                            debug_pc_o[N_TILES],

  // JTAG of the debug modules: the TAPs are chained from tile 0 (TDI) to the last tile (TDO)
  input  logic                                  jtag_tck_i,
  input  logic                                  jtag_tms_i,
  input  logic                                  jtag_trst_ni,
  input  logic                                  jtag_td_i,
  output logic                                  jtag_td_o,

  input  logic                                  fetch_enable_i,
  output logic                                  core_sleep_o[N_TILES],

  input  logic                                  wu_wfe_i,

  // Only west-side L2
  output floo_req_t  [N_TILES_Y-1:0]            l2_noc_req_o,
  input  floo_rsp_t  [N_TILES_Y-1:0]            l2_noc_rsp_i,
  input  floo_req_t  [N_TILES_Y-1:0]            l2_noc_req_i,
  output floo_rsp_t  [N_TILES_Y-1:0]            l2_noc_rsp_o,

  input  floo_wide_t [N_TILES_Y-1:0]            l2_noc_wide_i,
  output floo_wide_t [N_TILES_Y-1:0]            l2_noc_wide_o
`ifdef VERILATOR
  , output magia_tile_observe_t                  tile_observe_o[N_TILES]
`endif
);

/*******************************************************/
/**            Configuration Checks Beginning         **/
/*******************************************************/
`ifndef SYNTHESIS
  if (N_TILES_X != N_TILES_Y) begin : gen_square_mesh_check
    $fatal(1, "magia: only square meshes are supported, got %0dx%0d tiles", N_TILES_X, N_TILES_Y);
  end
`endif

/*******************************************************/
/**              Configuration Checks End             **/
/*******************************************************/
/**       Internal Signal Definitions Beginning       **/
/*******************************************************/

  logic[31:0] mhartid[N_TILES];

  // FlooNoC buses
  floo_req_t  [N_TILES-1:0] tile_south_req_in,  tile_south_req_out;
  floo_rsp_t  [N_TILES-1:0] tile_south_rsp_in,  tile_south_rsp_out;
  floo_wide_t [N_TILES-1:0] tile_south_wide_in, tile_south_wide_out;
  floo_req_t  [N_TILES-1:0] tile_east_req_in,   tile_east_req_out;
  floo_rsp_t  [N_TILES-1:0] tile_east_rsp_in,   tile_east_rsp_out;
  floo_wide_t [N_TILES-1:0] tile_east_wide_in,  tile_east_wide_out;
  floo_req_t  [N_TILES-1:0] tile_north_req_in,  tile_north_req_out;
  floo_rsp_t  [N_TILES-1:0] tile_north_rsp_in,  tile_north_rsp_out;
  floo_wide_t [N_TILES-1:0] tile_north_wide_in, tile_north_wide_out;
  floo_req_t  [N_TILES-1:0] tile_west_req_in,   tile_west_req_out;
  floo_rsp_t  [N_TILES-1:0] tile_west_rsp_in,   tile_west_rsp_out;
  floo_wide_t [N_TILES-1:0] tile_west_wide_in,  tile_west_wide_out;

`ifdef MAGIA_FSYNC
  // Tile side of the 1D FractalSync links: tile ports bind to these 
  magia_tile_pkg::ht_tile_fsync_req_t [N_TILES-1:0] ht_fsync_req;
  magia_tile_pkg::ht_tile_fsync_rsp_t [N_TILES-1:0] ht_fsync_rsp;
  magia_tile_pkg::vt_tile_fsync_req_t [N_TILES-1:0] vt_fsync_req;
  magia_tile_pkg::vt_tile_fsync_rsp_t [N_TILES-1:0] vt_fsync_rsp;

  // Tile links of the FractalSync tree (single link per tile)
  magia_tile_pkg::ht_tile_fsync_req_t ht_tile_fsync_req[N_TILES][1];
  magia_tile_pkg::ht_tile_fsync_rsp_t ht_tile_fsync_rsp[N_TILES][1];
  magia_tile_pkg::hn_tile_fsync_req_t hn_tile_fsync_req[N_TILES];
  magia_tile_pkg::hn_tile_fsync_rsp_t hn_tile_fsync_rsp[N_TILES];
  magia_tile_pkg::vt_tile_fsync_req_t vt_tile_fsync_req[N_TILES][1];
  magia_tile_pkg::vt_tile_fsync_rsp_t vt_tile_fsync_rsp[N_TILES][1];
  magia_tile_pkg::vn_tile_fsync_req_t vn_tile_fsync_req[N_TILES];
  magia_tile_pkg::vn_tile_fsync_rsp_t vn_tile_fsync_rsp[N_TILES];
`endif

/*******************************************************/
/**          Internal Signal Definitions End          **/
/*******************************************************/
/**            Hardwired Signals Beginning            **/
/*******************************************************/

  for (genvar i = 0; i < N_TILES; i++) begin: gen_mhartid
    assign mhartid[i] = i;
  end

`ifdef MAGIA_FSYNC
  for (genvar i = 0; i < N_TILES; i++) begin: gen_fsync_links
    assign ht_tile_fsync_req[i][0] = ht_fsync_req[i];
    assign ht_fsync_rsp[i]         = ht_tile_fsync_rsp[i][0];
    assign vt_tile_fsync_req[i][0] = vt_fsync_req[i];
    assign vt_fsync_rsp[i]         = vt_tile_fsync_rsp[i][0];
  end
`endif

/*******************************************************/
/**               Hardwired Signals End               **/
/*******************************************************/
/**               MAGIA Tiles Beginning               **/
/*******************************************************/

  logic[N_TILES:0] jtag_td;

  assign jtag_td[0] = jtag_td_i;
  assign jtag_td_o  = jtag_td[N_TILES];

  for (genvar i = 0; i < N_TILES_Y; i++) begin: gen_y_tile
    for (genvar j = 0; j < N_TILES_X; j++) begin: gen_x_tile
`ifdef VERILATOR
      magia_tile_hier #(
        .TileCfg ( TILE_CFGS[i*N_TILES_X+j] )
      ) i_magia_tile (
`else
      magia_tile #(
        .TileCfg ( TILE_CFGS[i*N_TILES_X+j] )
      ) i_magia_tile (
`endif
        .clk_i                                                     ,
        .rst_ni                                                    ,
        .test_mode_i                                               ,
        .tile_enable_i                                             ,

        .noc_south_req_o     ( tile_south_req_out[i*N_TILES_X+j]     ),
        .noc_south_rsp_i     ( tile_south_rsp_in[i*N_TILES_X+j]      ),
        .noc_south_wide_o    ( tile_south_wide_out[i*N_TILES_X+j]    ),
        .noc_east_req_o      ( tile_east_req_out[i*N_TILES_X+j]      ),
        .noc_east_rsp_i      ( tile_east_rsp_in[i*N_TILES_X+j]       ),
        .noc_east_wide_o     ( tile_east_wide_out[i*N_TILES_X+j]     ),
        .noc_north_req_o     ( tile_north_req_out[i*N_TILES_X+j]     ),
        .noc_north_rsp_i     ( tile_north_rsp_in[i*N_TILES_X+j]      ),
        .noc_north_wide_o    ( tile_north_wide_out[i*N_TILES_X+j]    ),
        .noc_west_req_o      ( tile_west_req_out[i*N_TILES_X+j]      ),
        .noc_west_rsp_i      ( tile_west_rsp_in[i*N_TILES_X+j]       ),
        .noc_west_wide_o     ( tile_west_wide_out[i*N_TILES_X+j]     ),

        .noc_south_req_i     ( tile_south_req_in[i*N_TILES_X+j]   ),
        .noc_south_rsp_o     ( tile_south_rsp_out[i*N_TILES_X+j]  ),
        .noc_south_wide_i    ( tile_south_wide_in[i*N_TILES_X+j]  ),
        .noc_east_req_i      ( tile_east_req_in[i*N_TILES_X+j]    ),
        .noc_east_rsp_o      ( tile_east_rsp_out[i*N_TILES_X+j]   ),
        .noc_east_wide_i     ( tile_east_wide_in[i*N_TILES_X+j]   ),
        .noc_north_req_i     ( tile_north_req_in[i*N_TILES_X+j]   ),
        .noc_north_rsp_o     ( tile_north_rsp_out[i*N_TILES_X+j]  ),
        .noc_north_wide_i    ( tile_north_wide_in[i*N_TILES_X+j]  ),
        .noc_west_req_i      ( tile_west_req_in[i*N_TILES_X+j]    ),
        .noc_west_rsp_o      ( tile_west_rsp_out[i*N_TILES_X+j]   ),
        .noc_west_wide_i     ( tile_west_wide_in[i*N_TILES_X+j]   ),

        .x_id_i              ( {{(32-$clog2(N_TILES_X+1)){1'b0}}, CollectiveSam[i*N_TILES_X+j].idx.id.x}  ),
        .y_id_i              ( {{(32-$clog2(N_TILES_Y)){1'b0}}, CollectiveSam[i*N_TILES_X+j].idx.id.y}    ),
  
`ifdef MAGIA_FSYNC
        .ht_fsync_req_o      ( ht_fsync_req[i*N_TILES_X+j]      ),
        .ht_fsync_rsp_i      ( ht_fsync_rsp[i*N_TILES_X+j]      ),
        .hn_fsync_req_o      ( hn_tile_fsync_req[i*N_TILES_X+j]    ),
        .hn_fsync_rsp_i      ( hn_tile_fsync_rsp[i*N_TILES_X+j]    ),
        .vt_fsync_req_o      ( vt_fsync_req[i*N_TILES_X+j]      ),
        .vt_fsync_rsp_i      ( vt_fsync_rsp[i*N_TILES_X+j]      ),
        .vn_fsync_req_o      ( vn_tile_fsync_req[i*N_TILES_X+j]    ),
        .vn_fsync_rsp_i      ( vn_tile_fsync_rsp[i*N_TILES_X+j]    ),
`endif
        
        .scan_cg_en_i                                                 ,
  
        .boot_addr_i                                                  ,
        .mtvec_addr_i                                                 ,
        .dm_halt_addr_i                                               ,
        .dm_exception_addr_i                                          ,
        .mhartid_i           ( mhartid[i*N_TILES_X+j]                ),
        .mimpid_patch_i                                               ,
  
        .mcycle_o            ( mcycle_o[i*N_TILES_X+j]               ),
        .time_i                                                       ,
  
        .irq_i               ( irq_i[i*N_TILES_X+j]                  ),
  
        .debug_req_i         ( debug_req_i                      ),
        .debug_havereset_o   ( debug_havereset_o[i*N_TILES_X+j] ),
        .debug_running_o     ( debug_running_o[i*N_TILES_X+j]   ),
        .debug_halted_o      ( debug_halted_o[i*N_TILES_X+j]    ),
        .debug_pc_valid_o    ( debug_pc_valid_o[i*N_TILES_X+j]  ),
        .debug_pc_o          ( debug_pc_o[i*N_TILES_X+j]        ),

        .jtag_tck_i          ( jtag_tck_i                       ),
        .jtag_tms_i          ( jtag_tms_i                       ),
        .jtag_trst_ni        ( jtag_trst_ni                     ),
        .jtag_td_i           ( jtag_td[i*N_TILES_X+j]           ),
        .jtag_td_o           ( jtag_td[i*N_TILES_X+j+1]         ),
  
        .fetch_enable_i                                               ,
        .core_sleep_o        ( core_sleep_o[i*N_TILES_X+j]           ),
        .wu_wfe_i
`ifdef VERILATOR
        , .observe_o         ( tile_observe_o[i*N_TILES_X+j]      )
`endif
      );

      if (i == 0) begin : gen_first_row
        if (j == 0) begin : gen_top_left
          assign tile_north_req_in[i*N_TILES_X+j]  = '0;
          assign tile_north_rsp_in[i*N_TILES_X+j]  = '0;
          assign tile_north_wide_in[i*N_TILES_X+j] = '0;
          assign tile_west_req_in[i*N_TILES_X+j]   = l2_noc_req_i[i];
          assign tile_west_rsp_in[i*N_TILES_X+j]   = l2_noc_rsp_i[i];
          assign tile_west_wide_in[i*N_TILES_X+j]  = l2_noc_wide_i[i];
          assign l2_noc_rsp_o[i]                   = tile_west_rsp_out[i*N_TILES_X+j];
          assign l2_noc_req_o[i]                   = tile_west_req_out[i*N_TILES_X+j];
          assign l2_noc_wide_o[i]                  = tile_west_wide_out[i*N_TILES_X+j];
          assign tile_south_req_in[i*N_TILES_X+j]  = tile_north_req_out[(i+1)*N_TILES_X+j];
          assign tile_south_rsp_in[i*N_TILES_X+j]  = tile_north_rsp_out[(i+1)*N_TILES_X+j];
          assign tile_south_wide_in[i*N_TILES_X+j] = tile_north_wide_out[(i+1)*N_TILES_X+j];
          assign tile_east_req_in[i*N_TILES_X+j]   = tile_west_req_out[i*N_TILES_X+j+1];
          assign tile_east_rsp_in[i*N_TILES_X+j]   = tile_west_rsp_out[i*N_TILES_X+j+1];
          assign tile_east_wide_in[i*N_TILES_X+j]  = tile_west_wide_out[i*N_TILES_X+j+1];
        end else if (j == N_TILES_X-1) begin : gen_top_right
          assign tile_north_req_in[i*N_TILES_X+j]  = '0;
          assign tile_north_rsp_in[i*N_TILES_X+j]  = '0;
          assign tile_north_wide_in[i*N_TILES_X+j] = '0;
          assign tile_west_req_in[i*N_TILES_X+j]   = tile_east_req_out[i*N_TILES_X+j-1];
          assign tile_west_rsp_in[i*N_TILES_X+j]   = tile_east_rsp_out[i*N_TILES_X+j-1];
          assign tile_west_wide_in[i*N_TILES_X+j]  = tile_east_wide_out[i*N_TILES_X+j-1];
          assign tile_south_req_in[i*N_TILES_X+j]  = tile_north_req_out[(i+1)*N_TILES_X+j];
          assign tile_south_rsp_in[i*N_TILES_X+j]  = tile_north_rsp_out[(i+1)*N_TILES_X+j];
          assign tile_south_wide_in[i*N_TILES_X+j] = tile_north_wide_out[(i+1)*N_TILES_X+j];
          assign tile_east_req_in[i*N_TILES_X+j]   = '0;
          assign tile_east_rsp_in[i*N_TILES_X+j]   = '0;
          assign tile_east_wide_in[i*N_TILES_X+j]  = '0;
        end else if ((j > 0) && (j < (N_TILES_X-1))) begin : gen_top_edge
          assign tile_north_req_in[i*N_TILES_X+j]  = '0;
          assign tile_north_rsp_in[i*N_TILES_X+j]  = '0;
          assign tile_north_wide_in[i*N_TILES_X+j] = '0;
          assign tile_west_req_in[i*N_TILES_X+j]   = tile_east_req_out[i*N_TILES_X+j-1];
          assign tile_west_rsp_in[i*N_TILES_X+j]   = tile_east_rsp_out[i*N_TILES_X+j-1];
          assign tile_west_wide_in[i*N_TILES_X+j]  = tile_east_wide_out[i*N_TILES_X+j-1];
          assign tile_south_req_in[i*N_TILES_X+j]  = tile_north_req_out[(i+1)*N_TILES_X+j];
          assign tile_south_rsp_in[i*N_TILES_X+j]  = tile_north_rsp_out[(i+1)*N_TILES_X+j];
          assign tile_south_wide_in[i*N_TILES_X+j] = tile_north_wide_out[(i+1)*N_TILES_X+j];
          assign tile_east_req_in[i*N_TILES_X+j]   = tile_west_req_out[i*N_TILES_X+j+1];
          assign tile_east_rsp_in[i*N_TILES_X+j]   = tile_west_rsp_out[i*N_TILES_X+j+1];
          assign tile_east_wide_in[i*N_TILES_X+j]  = tile_west_wide_out[i*N_TILES_X+j+1];
        end
      end else if (i == N_TILES_Y-1) begin : gen_last_row
        if (j == 0) begin : gen_bottom_left
          assign tile_north_req_in[i*N_TILES_X+j]  = tile_south_req_out[(i-1)*N_TILES_X+j];
          assign tile_north_rsp_in[i*N_TILES_X+j]  = tile_south_rsp_out[(i-1)*N_TILES_X+j];
          assign tile_north_wide_in[i*N_TILES_X+j] = tile_south_wide_out[(i-1)*N_TILES_X+j];
          assign tile_west_req_in[i*N_TILES_X+j]   = l2_noc_req_i[i];
          assign tile_west_rsp_in[i*N_TILES_X+j]   = l2_noc_rsp_i[i];
          assign tile_west_wide_in[i*N_TILES_X+j]  = l2_noc_wide_i[i];
          assign l2_noc_rsp_o[i]                   = tile_west_rsp_out[i*N_TILES_X+j];
          assign l2_noc_req_o[i]                   = tile_west_req_out[i*N_TILES_X+j];
          assign l2_noc_wide_o[i]                  = tile_west_wide_out[i*N_TILES_X+j];
          assign tile_south_req_in[i*N_TILES_X+j]  = '0;
          assign tile_south_rsp_in[i*N_TILES_X+j]  = '0;
          assign tile_south_wide_in[i*N_TILES_X+j] = '0;
          assign tile_east_req_in[i*N_TILES_X+j]   = tile_west_req_out[i*N_TILES_X+j+1];
          assign tile_east_rsp_in[i*N_TILES_X+j]   = tile_west_rsp_out[i*N_TILES_X+j+1];
          assign tile_east_wide_in[i*N_TILES_X+j]  = tile_west_wide_out[i*N_TILES_X+j+1];
        end else if (j == N_TILES_X-1) begin : gen_bottom_right
          assign tile_north_req_in[i*N_TILES_X+j]  = tile_south_req_out[(i-1)*N_TILES_X+j];
          assign tile_north_rsp_in[i*N_TILES_X+j]  = tile_south_rsp_out[(i-1)*N_TILES_X+j];
          assign tile_north_wide_in[i*N_TILES_X+j] = tile_south_wide_out[(i-1)*N_TILES_X+j];
          assign tile_west_req_in[i*N_TILES_X+j]   = tile_east_req_out[i*N_TILES_X+j-1];
          assign tile_west_rsp_in[i*N_TILES_X+j]   = tile_east_rsp_out[i*N_TILES_X+j-1];
          assign tile_west_wide_in[i*N_TILES_X+j]  = tile_east_wide_out[i*N_TILES_X+j-1];
          assign tile_south_req_in[i*N_TILES_X+j]  = '0;
          assign tile_south_rsp_in[i*N_TILES_X+j]  = '0;
          assign tile_south_wide_in[i*N_TILES_X+j] = '0;
          assign tile_east_req_in[i*N_TILES_X+j]   = '0;
          assign tile_east_rsp_in[i*N_TILES_X+j]   = '0;
          assign tile_east_wide_in[i*N_TILES_X+j]  = '0;
        end else if ((j > 0) && (j < (N_TILES_X-1))) begin : gen_bottom_edge
          assign tile_north_req_in[i*N_TILES_X+j]  = tile_south_req_out[(i-1)*N_TILES_X+j];
          assign tile_north_rsp_in[i*N_TILES_X+j]  = tile_south_rsp_out[(i-1)*N_TILES_X+j];
          assign tile_north_wide_in[i*N_TILES_X+j] = tile_south_wide_out[(i-1)*N_TILES_X+j];
          assign tile_west_req_in[i*N_TILES_X+j]   = tile_east_req_out[i*N_TILES_X+j-1];
          assign tile_west_rsp_in[i*N_TILES_X+j]   = tile_east_rsp_out[i*N_TILES_X+j-1];
          assign tile_west_wide_in[i*N_TILES_X+j]  = tile_east_wide_out[i*N_TILES_X+j-1];
          assign tile_south_req_in[i*N_TILES_X+j]  = '0;
          assign tile_south_rsp_in[i*N_TILES_X+j]  = '0;
          assign tile_south_wide_in[i*N_TILES_X+j] = '0;
          assign tile_east_req_in[i*N_TILES_X+j]   = tile_west_req_out[i*N_TILES_X+j+1];
          assign tile_east_rsp_in[i*N_TILES_X+j]   = tile_west_rsp_out[i*N_TILES_X+j+1];
          assign tile_east_wide_in[i*N_TILES_X+j]  = tile_west_wide_out[i*N_TILES_X+j+1];
        end
      end else if (j == 0 && i != 0 && i != N_TILES_Y-1) begin : gen_left_edge
        assign tile_north_req_in[i*N_TILES_X+j]  = tile_south_req_out[(i-1)*N_TILES_X+j];
        assign tile_north_rsp_in[i*N_TILES_X+j]  = tile_south_rsp_out[(i-1)*N_TILES_X+j];
        assign tile_north_wide_in[i*N_TILES_X+j] = tile_south_wide_out[(i-1)*N_TILES_X+j];
        assign tile_west_req_in[i*N_TILES_X+j]   = l2_noc_req_i[i];
        assign tile_west_rsp_in[i*N_TILES_X+j]   = l2_noc_rsp_i[i];
        assign tile_west_wide_in[i*N_TILES_X+j]  = l2_noc_wide_i[i];
        assign l2_noc_rsp_o[i]                   = tile_west_rsp_out[i*N_TILES_X+j];
        assign l2_noc_req_o[i]                   = tile_west_req_out[i*N_TILES_X+j];
        assign l2_noc_wide_o[i]                  = tile_west_wide_out[i*N_TILES_X+j];
        assign tile_south_req_in[i*N_TILES_X+j]  = tile_north_req_out[(i+1)*N_TILES_X+j];
        assign tile_south_rsp_in[i*N_TILES_X+j]  = tile_north_rsp_out[(i+1)*N_TILES_X+j];
        assign tile_south_wide_in[i*N_TILES_X+j] = tile_north_wide_out[(i+1)*N_TILES_X+j];
        assign tile_east_req_in[i*N_TILES_X+j]   = tile_west_req_out[i*N_TILES_X+j+1];
        assign tile_east_rsp_in[i*N_TILES_X+j]   = tile_west_rsp_out[i*N_TILES_X+j+1];
        assign tile_east_wide_in[i*N_TILES_X+j]  = tile_west_wide_out[i*N_TILES_X+j+1];
      end else if (j == N_TILES_X-1 && i != 0 && i != N_TILES_Y-1) begin : gen_right_edge
        assign tile_north_req_in[i*N_TILES_X+j]  = tile_south_req_out[(i-1)*N_TILES_X+j];
        assign tile_north_rsp_in[i*N_TILES_X+j]  = tile_south_rsp_out[(i-1)*N_TILES_X+j];
        assign tile_north_wide_in[i*N_TILES_X+j] = tile_south_wide_out[(i-1)*N_TILES_X+j];
        assign tile_west_req_in[i*N_TILES_X+j]   = tile_east_req_out[i*N_TILES_X+j-1];
        assign tile_west_rsp_in[i*N_TILES_X+j]   = tile_east_rsp_out[i*N_TILES_X+j-1];
        assign tile_west_wide_in[i*N_TILES_X+j]  = tile_east_wide_out[i*N_TILES_X+j-1];
        assign tile_south_req_in[i*N_TILES_X+j]  = tile_north_req_out[(i+1)*N_TILES_X+j];
        assign tile_south_rsp_in[i*N_TILES_X+j]  = tile_north_rsp_out[(i+1)*N_TILES_X+j];
        assign tile_south_wide_in[i*N_TILES_X+j] = tile_north_wide_out[(i+1)*N_TILES_X+j];
        assign tile_east_req_in[i*N_TILES_X+j]   = '0;
        assign tile_east_rsp_in[i*N_TILES_X+j]   = '0;
        assign tile_east_wide_in[i*N_TILES_X+j]  = '0;
      end else begin : gen_center
        assign tile_north_req_in[i*N_TILES_X+j]  = tile_south_req_out[(i-1)*N_TILES_X+j];
        assign tile_north_rsp_in[i*N_TILES_X+j]  = tile_south_rsp_out[(i-1)*N_TILES_X+j];
        assign tile_north_wide_in[i*N_TILES_X+j] = tile_south_wide_out[(i-1)*N_TILES_X+j];
        assign tile_west_req_in[i*N_TILES_X+j]   = tile_east_req_out[i*N_TILES_X+j-1];
        assign tile_west_rsp_in[i*N_TILES_X+j]   = tile_east_rsp_out[i*N_TILES_X+j-1];
        assign tile_west_wide_in[i*N_TILES_X+j]  = tile_east_wide_out[i*N_TILES_X+j-1];
        assign tile_south_req_in[i*N_TILES_X+j]  = tile_north_req_out[(i+1)*N_TILES_X+j];
        assign tile_south_rsp_in[i*N_TILES_X+j]  = tile_north_rsp_out[(i+1)*N_TILES_X+j];
        assign tile_south_wide_in[i*N_TILES_X+j] = tile_north_wide_out[(i+1)*N_TILES_X+j];
        assign tile_east_req_in[i*N_TILES_X+j]   = tile_west_req_out[i*N_TILES_X+j+1];
        assign tile_east_rsp_in[i*N_TILES_X+j]   = tile_west_rsp_out[i*N_TILES_X+j+1];
        assign tile_east_wide_in[i*N_TILES_X+j]  = tile_west_wide_out[i*N_TILES_X+j+1];
      end
    end
  end

/*******************************************************/
/**                  MAGIA Tiles End                  **/
/*******************************************************/
/**           FractalSync Network Beginning           **/
/*******************************************************/

`ifdef MAGIA_FSYNC
  magia_pkg::h_root_fsync_req_t h_root_fsync_req[1][1]; // Single node, single link root node out interface
  magia_pkg::h_root_fsync_rsp_t h_root_fsync_rsp[1][1]; // Single node, single link root node out interface
  magia_pkg::v_root_fsync_req_t v_root_fsync_req[1][1]; // Single node, single link root node out interface
  magia_pkg::v_root_fsync_rsp_t v_root_fsync_rsp[1][1]; // Single node, single link root node out interface

  assign h_root_fsync_rsp[0][0].wake    = 1'b0;
  assign h_root_fsync_rsp[0][0].sig.lvl = '0;
  assign h_root_fsync_rsp[0][0].sig.id  = '0;
  assign h_root_fsync_rsp[0][0].error   = 1'b0;
  assign v_root_fsync_rsp[0][0].wake    = 1'b0;
  assign v_root_fsync_rsp[0][0].sig.lvl = '0;
  assign v_root_fsync_rsp[0][0].sig.id  = '0;
  assign v_root_fsync_rsp[0][0].error   = 1'b0;

  if ((N_TILES_Y == 2) && (N_TILES_X == 2)) begin: gen_2x2_fsync
    fractal_sync_2x2 i_mesh_fsync (
      .clk_i                                  ,
      .rst_ni                                 ,
      .h_1d_fsync_req_i  ( ht_tile_fsync_req ),
      .h_1d_fsync_rsp_o  ( ht_tile_fsync_rsp ),
      .v_1d_fsync_req_i  ( vt_tile_fsync_req ),
      .v_1d_fsync_rsp_o  ( vt_tile_fsync_rsp ),
      .h_nbr_fsycn_req_i ( hn_tile_fsync_req ),
      .h_nbr_fsycn_rsp_o ( hn_tile_fsync_rsp ),
      .v_nbr_fsycn_req_i ( vn_tile_fsync_req ),
      .v_nbr_fsycn_rsp_o ( vn_tile_fsync_rsp ),
      .h_2d_fsync_req_o  ( h_root_fsync_req  ),
      .h_2d_fsync_rsp_i  ( h_root_fsync_rsp  ),
      .v_2d_fsync_req_o  ( v_root_fsync_req  ),
      .v_2d_fsync_rsp_i  ( v_root_fsync_rsp  )
    );
  end else if ((N_TILES_Y == 4) && (N_TILES_X == 4)) begin: gen_4x4_fsync
    fractal_sync_4x4 i_mesh_fsync (
      .clk_i                                  ,
      .rst_ni                                 ,
      .h_1d_fsync_req_i  ( ht_tile_fsync_req ),
      .h_1d_fsync_rsp_o  ( ht_tile_fsync_rsp ),
      .v_1d_fsync_req_i  ( vt_tile_fsync_req ),
      .v_1d_fsync_rsp_o  ( vt_tile_fsync_rsp ),
      .h_nbr_fsycn_req_i ( hn_tile_fsync_req ),
      .h_nbr_fsycn_rsp_o ( hn_tile_fsync_rsp ),
      .v_nbr_fsycn_req_i ( vn_tile_fsync_req ),
      .v_nbr_fsycn_rsp_o ( vn_tile_fsync_rsp ),
      .h_2d_fsync_req_o  ( h_root_fsync_req  ),
      .h_2d_fsync_rsp_i  ( h_root_fsync_rsp  ),
      .v_2d_fsync_req_o  ( v_root_fsync_req  ),
      .v_2d_fsync_rsp_i  ( v_root_fsync_rsp  )
    );
  end else if ((N_TILES_Y == 8) && (N_TILES_X == 8)) begin: gen_8x8_fsync
    fractal_sync_8x8 i_mesh_fsync (
      .clk_i                                  ,
      .rst_ni                                 ,
      .h_1d_fsync_req_i  ( ht_tile_fsync_req ),
      .h_1d_fsync_rsp_o  ( ht_tile_fsync_rsp ),
      .v_1d_fsync_req_i  ( vt_tile_fsync_req ),
      .v_1d_fsync_rsp_o  ( vt_tile_fsync_rsp ),
      .h_nbr_fsycn_req_i ( hn_tile_fsync_req ),
      .h_nbr_fsycn_rsp_o ( hn_tile_fsync_rsp ),
      .v_nbr_fsycn_req_i ( vn_tile_fsync_req ),
      .v_nbr_fsycn_rsp_o ( vn_tile_fsync_rsp ),
      .h_2d_fsync_req_o  ( h_root_fsync_req  ),
      .h_2d_fsync_rsp_i  ( h_root_fsync_rsp  ),
      .v_2d_fsync_req_o  ( v_root_fsync_req  ),
      .v_2d_fsync_rsp_i  ( v_root_fsync_rsp  )
    );
  end else if ((N_TILES_Y == 16) && (N_TILES_X == 16)) begin: gen_16x16_fsync
    fractal_sync_16x16 i_mesh_fsync (
      .clk_i                                  ,
      .rst_ni                                 ,
      .h_1d_fsync_req_i  ( ht_tile_fsync_req ),
      .h_1d_fsync_rsp_o  ( ht_tile_fsync_rsp ),
      .v_1d_fsync_req_i  ( vt_tile_fsync_req ),
      .v_1d_fsync_rsp_o  ( vt_tile_fsync_rsp ),
      .h_nbr_fsycn_req_i ( hn_tile_fsync_req ),
      .h_nbr_fsycn_rsp_o ( hn_tile_fsync_rsp ),
      .v_nbr_fsycn_req_i ( vn_tile_fsync_req ),
      .v_nbr_fsycn_rsp_o ( vn_tile_fsync_rsp ),
      .h_2d_fsync_req_o  ( h_root_fsync_req  ),
      .h_2d_fsync_rsp_i  ( h_root_fsync_rsp  ),
      .v_2d_fsync_req_o  ( v_root_fsync_req  ),
      .v_2d_fsync_rsp_i  ( v_root_fsync_rsp  )
    );
  end else if ((N_TILES_Y == 32) && (N_TILES_X == 32)) begin: gen_32x32_fsync
    fractal_sync_32x32 i_mesh_fsync (
      .clk_i                                  ,
      .rst_ni                                 ,
      .h_1d_fsync_req_i  ( ht_tile_fsync_req ),
      .h_1d_fsync_rsp_o  ( ht_tile_fsync_rsp ),
      .v_1d_fsync_req_i  ( vt_tile_fsync_req ),
      .v_1d_fsync_rsp_o  ( vt_tile_fsync_rsp ),
      .h_nbr_fsycn_req_i ( hn_tile_fsync_req ),
      .h_nbr_fsycn_rsp_o ( hn_tile_fsync_rsp ),
      .v_nbr_fsycn_req_i ( vn_tile_fsync_req ),
      .v_nbr_fsycn_rsp_o ( vn_tile_fsync_rsp ),
      .h_2d_fsync_req_o  ( h_root_fsync_req  ),
      .h_2d_fsync_rsp_i  ( h_root_fsync_rsp  ),
      .v_2d_fsync_req_o  ( v_root_fsync_req  ),
      .v_2d_fsync_rsp_i  ( v_root_fsync_rsp  )
    );
  end else begin: gen_unsupported_fsync
`ifndef SYNTHESIS
    $fatal(1,"FractalSync: unsupported mesh size %0dx%0d (supported: 2, 4, 8, 16, 32)",
           N_TILES_X, N_TILES_Y);
`endif
  end
`endif

/*******************************************************/
/**              FractalSync Network End              **/
/*******************************************************/

endmodule: magia
