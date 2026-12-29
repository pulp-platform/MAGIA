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
 * MAGIA Tile Fixture
 */

module magia_tile_fixture;

  import magia_tile_pkg::*;
  import magia_pkg::*;
  import magia_tile_tb_pkg::*;
  import floo_axi_nw_mesh_1x2_noc_pkg::*;

/*******************************************************/
/**        Internal Signal Definitions Beginning      **/
/*******************************************************/

  logic                              clk;
  logic                              rst_n;
  logic                              test_mode;
  logic                              tile_enable;

  floo_req_t                         noc_south_req_i;
  floo_rsp_t                         noc_south_rsp_o;
  floo_wide_t                        noc_south_wide_i;
  floo_req_t                         noc_south_req_o;
  floo_rsp_t                         noc_south_rsp_i;
  floo_wide_t                        noc_south_wide_o;

  floo_req_t                         noc_east_req_i;
  floo_rsp_t                         noc_east_rsp_o;
  floo_wide_t                        noc_east_wide_i;
  floo_req_t                         noc_east_req_o;
  floo_rsp_t                         noc_east_rsp_i;
  floo_wide_t                        noc_east_wide_o;

  floo_req_t                         noc_north_req_i;
  floo_rsp_t                         noc_north_rsp_o;
  floo_wide_t                        noc_north_wide_i;
  floo_req_t                         noc_north_req_o;
  floo_rsp_t                         noc_north_rsp_i;
  floo_wide_t                        noc_north_wide_o;

  floo_req_t                         noc_west_req_i;
  floo_rsp_t                         noc_west_rsp_o;
  floo_wide_t                        noc_west_wide_i;
  floo_req_t                         noc_west_req_o;
  floo_rsp_t                         noc_west_rsp_i;
  floo_wide_t                        noc_west_wide_o;

`ifdef MAGIA_FSYNC
  ht_tile_fsync_req_t                ht_fsync_req_o;
  ht_tile_fsync_rsp_t                ht_fsync_rsp_i;
  hn_tile_fsync_req_t                hn_fsync_req_o;
  hn_tile_fsync_rsp_t                hn_fsync_rsp_i;
  vt_tile_fsync_req_t                vt_fsync_req_o;
  vt_tile_fsync_rsp_t                vt_fsync_rsp_i;
  vn_tile_fsync_req_t                vn_fsync_req_o;
  vn_tile_fsync_rsp_t                vn_fsync_rsp_i;
`endif
  
  logic                              scan_cg_en;

  logic[31:0]                        boot_addr;
  logic[31:0]                        mtvec_addr;
  logic[31:0]                        dm_halt_addr;
  logic[31:0]                        dm_exception_addr;
  logic[31:0]                        mhartid;
  logic[ 3:0]                        mimpid_patch;

  logic[63:0]                        mcycle;
  logic[63:0]                        time_var;

  logic[magia_pkg::N_IRQ-1:0]        irq;

  logic debug_req;  // control-core only for the moment
  logic                              debug_havereset;
  logic                              debug_running;
  logic                              debug_halted;
  logic                              debug_pc_valid;
  logic[31:0]                        debug_pc;

  logic                              jtag_tck;
  logic                              jtag_tms;
  logic                              jtag_trst_n;
  logic                              jtag_tdi;
  logic                              jtag_tdo;

  logic                              fetch_enable;
  logic                              core_sleep;

/*******************************************************/
/**           Internal Signal Definitions End         **/
/*******************************************************/
/**                   DUT Beginning                   **/
/*******************************************************/

  magia_tile #(
    .TileCfg ( magia_tile_pkg::MagiaTileDefaultCfg )
  ) i_magia_tile (
    .clk_i               ( clk               ),
    .rst_ni              ( rst_n             ),
    .test_mode_i         ( test_mode         ),
    .tile_enable_i       ( tile_enable       ),

    .noc_south_req_i     ( noc_south_req_i   ),
    .noc_south_rsp_o     ( noc_south_rsp_o   ),
    .noc_south_wide_i    ( noc_south_wide_i  ),
    .noc_south_req_o     ( noc_south_req_o   ),
    .noc_south_rsp_i     ( noc_south_rsp_i   ),
    .noc_south_wide_o    ( noc_south_wide_o  ),

    .noc_east_req_i      ( noc_east_req_i    ),
    .noc_east_rsp_o      ( noc_east_rsp_o    ),
    .noc_east_wide_i     ( noc_east_wide_i   ),
    .noc_east_req_o      ( noc_east_req_o    ),
    .noc_east_rsp_i      ( noc_east_rsp_i    ),
    .noc_east_wide_o     ( noc_east_wide_o   ),

    .noc_north_req_i     ( noc_north_req_i   ),
    .noc_north_rsp_o     ( noc_north_rsp_o   ),
    .noc_north_wide_i    ( noc_north_wide_i  ),
    .noc_north_req_o     ( noc_north_req_o   ),
    .noc_north_rsp_i     ( noc_north_rsp_i   ),
    .noc_north_wide_o    ( noc_north_wide_o  ),

    .noc_west_req_i      ( noc_west_req_i    ),
    .noc_west_rsp_o      ( noc_west_rsp_o    ),
    .noc_west_wide_i     ( noc_west_wide_i   ),
    .noc_west_req_o      ( noc_west_req_o    ),
    .noc_west_rsp_i      ( noc_west_rsp_i    ),
    .noc_west_wide_o     ( noc_west_wide_o   ),

    .x_id_i              ( 1                 ),
    .y_id_i              ( 0                 ),

`ifdef MAGIA_FSYNC
    .ht_fsync_req_o      ( ht_fsync_req_o    ),
    .ht_fsync_rsp_i      ( ht_fsync_rsp_i    ),
    .hn_fsync_req_o      ( hn_fsync_req_o    ),
    .hn_fsync_rsp_i      ( hn_fsync_rsp_i    ),
    .vt_fsync_req_o      ( vt_fsync_req_o    ),
    .vt_fsync_rsp_i      ( vt_fsync_rsp_i    ),
    .vn_fsync_req_o      ( vn_fsync_req_o    ),
    .vn_fsync_rsp_i      ( vn_fsync_rsp_i    ),
`endif
    
    .scan_cg_en_i        ( scan_cg_en        ),

    .boot_addr_i         ( boot_addr         ),
    .mtvec_addr_i        ( mtvec_addr        ),
    .dm_halt_addr_i      ( dm_halt_addr      ),
    .dm_exception_addr_i ( dm_exception_addr ),
    .mhartid_i           ( mhartid           ),
    .mimpid_patch_i      ( mimpid_patch      ),

    .mcycle_o            ( mcycle            ),
    .time_i              ( time_var          ),

    .irq_i               ( irq               ),

    .debug_req_i         ( {{magia_tile_pkg::N_CLUSTER_CORES{1'b0}}, debug_req} ),
    .debug_havereset_o   ( debug_havereset   ),
    .debug_running_o     ( debug_running     ),
    .debug_halted_o      ( debug_halted      ),
    .debug_pc_valid_o    ( debug_pc_valid    ),
    .debug_pc_o          ( debug_pc          ),

    .jtag_tck_i          ( jtag_tck          ),
    .jtag_tms_i          ( jtag_tms          ),
    .jtag_trst_ni        ( jtag_trst_n       ),
    .jtag_td_i           ( jtag_tdi          ),
    .jtag_td_o           ( jtag_tdo          ),

    .fetch_enable_i      ( fetch_enable      ),
    .core_sleep_o        ( core_sleep        ),
    .wu_wfe_i            ( wu_wfe            )
  );

/*******************************************************/
/**                      DUT End                      **/
/*******************************************************/
/**                   VIP Beginning                   **/
/*******************************************************/

  magia_tile_vip vip (.*);

/*******************************************************/
/**                      VIP End                      **/
/*******************************************************/

endmodule: magia_tile_fixture
