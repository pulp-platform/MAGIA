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
 * Authors: Carlotta Chiarini, Fondazione Chips-IT
 
 * Collective Generator
 
 * Last stop before the narrow NoC. A write to the collective page of a tile becomes a collective operation:
 * its user field carries the operation and the mask of the tiles that take part.
 * The global registers of the own tile are reached through the router, like those of the others.
 * What is not L2, another tile or one of these is answered with a decode error.
 */

module collective_gen
  import magia_tile_pkg::*;
(
  input  logic                                clk_i,
  input  logic                                rst_ni,
  input  logic                                test_mode_i,

  input  logic [magia_pkg::ADDR_W-1:0]        tile_base_i,        // Base of the own mesh window
  input  logic [31:0]                         collective_mask_i,
  input  logic [3:0]                          collective_op_i,    // 0 is Unicast

  // From the AXI crossbar
  input  magia_pkg::axi_xbar_mst_req_t        slv_req_i,
  output magia_pkg::axi_xbar_mst_rsp_t        slv_rsp_o,
  // To the narrow NoC
  output magia_pkg::axi_xbar_mst_req_t        mst_req_o,
  input  magia_pkg::axi_xbar_mst_rsp_t        mst_rsp_i
);

  logic aw_page;
  logic aw_err;
  logic ar_err;

  magia_pkg::axi_xbar_mst_req_t coll_req;

  assign aw_page = is_coll_page_addr(slv_req_i.aw.addr);

  // The page takes only collective writes; the rest of the own window never leaves the tile
  assign aw_err = aw_page ? (collective_op_i == '0)
                          : ~(is_remote_addr(slv_req_i.aw.addr, tile_base_i) | is_tile_ctrl_addr(slv_req_i.aw.addr));
  assign ar_err = is_coll_page_addr(slv_req_i.ar.addr) |
                  ~(is_remote_addr(slv_req_i.ar.addr, tile_base_i) | is_tile_ctrl_addr(slv_req_i.ar.addr));

  // Page writes carry the mask and the operation of the collective, at an unchanged address
  always_comb begin
    coll_req         = slv_req_i;
    coll_req.aw.user = aw_page ? {collective_mask_i, collective_op_i} : '0;
    coll_req.ar.user = '0;
  end

  axi_err_gate #(
    .AxiIdWidth  ( magia_pkg::AXI_NOC_ID_W       ),
    .AxiLookBits ( AXI_ID_W                      ),
    .MaxTrans    ( 2*AxiXbarMaxMstTrans          ),
    .ATOPs       ( 1'b1                          ),
    .axi_req_t   ( magia_pkg::axi_xbar_mst_req_t ),
    .axi_rsp_t   ( magia_pkg::axi_xbar_mst_rsp_t )
  ) i_axi_err_gate (
    .clk_i       ( clk_i       ),
    .rst_ni      ( rst_ni      ),
    .test_mode_i ( test_mode_i ),
    .aw_err_i    ( aw_err      ),
    .ar_err_i    ( ar_err      ),
    .slv_req_i   ( coll_req    ),
    .slv_rsp_o   ( slv_rsp_o   ),
    .mst_req_o   ( mst_req_o   ),
    .mst_rsp_i   ( mst_rsp_i   )
  );

endmodule: collective_gen
