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
 * Isolates the AXI ports of the isle before its clock stops: open transactions end first.
 * Then requests to the isle get a decode error, and requests of the isle wait
 */

module magia_isle_isolate
  import magia_tile_pkg::*;
(
  input  logic                         clk_i,
  input  logic                         rst_ni,

  input  logic                         isolate_i,
  output logic                         isolated_o,

  // Narrow AXI: requests leaving the isle
  input  magia_pkg::axi_xbar_mst_req_t isle_narrow_mst_req_i,
  output magia_pkg::axi_xbar_mst_rsp_t isle_narrow_mst_rsp_o,
  output magia_pkg::axi_xbar_mst_req_t noc_narrow_mst_req_o,
  input  magia_pkg::axi_xbar_mst_rsp_t noc_narrow_mst_rsp_i,
  // Narrow AXI: requests entering the isle
  input  axi_xbar_slv_req_t            noc_narrow_slv_req_i,
  output axi_xbar_slv_rsp_t            noc_narrow_slv_rsp_o,
  output axi_xbar_slv_req_t            isle_narrow_slv_req_o,
  input  axi_xbar_slv_rsp_t            isle_narrow_slv_rsp_i,
  // Wide AXI: requests leaving the isle
  input  idma_axi_req_t                isle_wide_mst_req_i,
  output idma_axi_rsp_t                isle_wide_mst_rsp_o,
  output idma_axi_req_t                noc_wide_mst_req_o,
  input  idma_axi_rsp_t                noc_wide_mst_rsp_i,
  // Wide AXI: requests entering the isle
  input  idma_axi_req_t                noc_wide_slv_req_i,
  output idma_axi_rsp_t                noc_wide_slv_rsp_o,
  output idma_axi_req_t                isle_wide_slv_req_o,
  input  idma_axi_rsp_t                isle_wide_slv_rsp_i
);

  logic [3:0] isolated;

  assign isolated_o = &isolated;

  axi_isolate #(
    .NumPending           ( NocMaxTrans                   ),
    .TerminateTransaction ( 1'b0                          ),
    .AtopSupport          ( 1'b1                          ),
    .AxiAddrWidth         ( magia_pkg::ADDR_W             ),
    .AxiDataWidth         ( magia_pkg::DATA_W             ),
    .AxiIdWidth           ( magia_pkg::AXI_NOC_ID_W       ),
    .AxiUserWidth         ( magia_pkg::AXI_NOC_U_W        ),
    .axi_req_t            ( magia_pkg::axi_xbar_mst_req_t ),
    .axi_resp_t           ( magia_pkg::axi_xbar_mst_rsp_t )
  ) i_narrow_mst_isolate (
    .clk_i      ( clk_i                 ),
    .rst_ni     ( rst_ni                ),
    .slv_req_i  ( isle_narrow_mst_req_i ),
    .slv_resp_o ( isle_narrow_mst_rsp_o ),
    .mst_req_o  ( noc_narrow_mst_req_o  ),
    .mst_resp_i ( noc_narrow_mst_rsp_i  ),
    .isolate_i  ( isolate_i             ),
    .isolated_o ( isolated[0]           )
  );

  isle_slv_isolate #(
    .MaxTrans    ( NocMaxTrans        ),
    .AtopSupport ( 1'b1               ),
    .AddrWidth   ( magia_pkg::ADDR_W  ),
    .DataWidth   ( magia_pkg::DATA_W  ),
    .IdWidth     ( AXI_ID_W           ),
    .UserWidth   ( AXI_U_W            ),
    .axi_req_t   ( axi_xbar_slv_req_t ),
    .axi_rsp_t   ( axi_xbar_slv_rsp_t )
  ) i_narrow_slv_isolate (
    .clk_i      ( clk_i                 ),
    .rst_ni     ( rst_ni                ),
    .isolate_i  ( isolate_i             ),
    .isolated_o ( isolated[1]           ),
    .slv_req_i  ( noc_narrow_slv_req_i  ),
    .slv_rsp_o  ( noc_narrow_slv_rsp_o  ),
    .mst_req_o  ( isle_narrow_slv_req_o ),
    .mst_rsp_i  ( isle_narrow_slv_rsp_i )
  );

  axi_isolate #(
    .NumPending           ( NocMaxTrans     ),
    .TerminateTransaction ( 1'b0            ),
    .AtopSupport          ( 1'b0            ),
    .AxiAddrWidth         ( iDMA_AddrWidth  ),
    .AxiDataWidth         ( iDMA_DataWidth  ),
    .AxiIdWidth           ( iDMA_AxiIdWidth ),
    .AxiUserWidth         ( iDMA_UserWidth  ),
    .axi_req_t            ( idma_axi_req_t  ),
    .axi_resp_t           ( idma_axi_rsp_t  )
  ) i_wide_mst_isolate (
    .clk_i      ( clk_i               ),
    .rst_ni     ( rst_ni              ),
    .slv_req_i  ( isle_wide_mst_req_i ),
    .slv_resp_o ( isle_wide_mst_rsp_o ),
    .mst_req_o  ( noc_wide_mst_req_o  ),
    .mst_resp_i ( noc_wide_mst_rsp_i  ),
    .isolate_i  ( isolate_i           ),
    .isolated_o ( isolated[2]         )
  );

  isle_slv_isolate #(
    .MaxTrans    ( NocMaxTrans     ),
    .AtopSupport ( 1'b0            ),
    .AddrWidth   ( iDMA_AddrWidth  ),
    .DataWidth   ( iDMA_DataWidth  ),
    .IdWidth     ( iDMA_AxiIdWidth ),
    .UserWidth   ( iDMA_UserWidth  ),
    .axi_req_t   ( idma_axi_req_t  ),
    .axi_rsp_t   ( idma_axi_rsp_t  )
  ) i_wide_slv_isolate (
    .clk_i      ( clk_i               ),
    .rst_ni     ( rst_ni              ),
    .isolate_i  ( isolate_i           ),
    .isolated_o ( isolated[3]         ),
    .slv_req_i  ( noc_wide_slv_req_i  ),
    .slv_rsp_o  ( noc_wide_slv_rsp_o  ),
    .mst_req_o  ( isle_wide_slv_req_o ),
    .mst_rsp_i  ( isle_wide_slv_rsp_i )
  );

endmodule : magia_isle_isolate
