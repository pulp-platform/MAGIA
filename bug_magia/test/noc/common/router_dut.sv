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
 * floo_nw_router with the parameters of hw/tile/magia_tile.sv
 */

module router_dut
  import floo_pkg::*;
  import noc_tb_pkg::*;
(
  input  logic             clk_i,
  input  logic             rst_ni,
  input  id_t              id_i,
  input  floo_req_t  [4:0] req_i,
  output floo_req_t  [4:0] req_o,
  input  floo_rsp_t  [4:0] rsp_i,
  output floo_rsp_t  [4:0] rsp_o,
  input  floo_wide_t [4:0] wide_i,
  output floo_wide_t [4:0] wide_o
);
  red_narrow_req_t alu_req;
  red_narrow_rsp_t alu_rsp;
  logic [63:0]     alu_result;

  floo_nw_router #(
    .AxiCfgN          ( AxiCfgN          ),
    .AxiCfgW          ( AxiCfgW          ),
    .RouteAlgo        ( XYRouting        ),
    .NumRoutes        ( 5                ),
    .NumInputs        ( 5                ),
    .NumOutputs       ( 5                ),
    .InFifoDepth      ( 2                ),
    .OutFifoDepth     ( 2                ),
    .NoLoopback       ( 1'b0             ),
    .CollectiveCfg    ( CollCfg          ),
    .id_t             ( id_t             ),
    .hdr_t            ( hdr_t            ),
    .floo_req_t       ( floo_req_t       ),
    .floo_rsp_t       ( floo_rsp_t       ),
    .floo_wide_t      ( floo_wide_t      ),
    .red_wide_req_t   ( red_wide_req_t   ),
    .red_wide_rsp_t   ( red_wide_rsp_t   ),
    .red_narrow_req_t ( red_narrow_req_t ),
    .red_narrow_rsp_t ( red_narrow_rsp_t )
  ) i_router (
    .clk_i,
    .rst_ni,
    .test_enable_i        ( 1'b0   ),
    .id_i,
    .id_route_map_i       ( '0     ),
    .floo_req_i           ( req_i  ),
    .floo_rsp_o           ( rsp_o  ),
    .floo_req_o           ( req_o  ),
    .floo_rsp_i           ( rsp_i  ),
    .floo_wide_i          ( wide_i ),
    .floo_wide_o          ( wide_o ),
    .offload_wide_req_o   (        ),
    .offload_wide_rsp_i   ( '0     ),
    .offload_narrow_req_o ( alu_req ),
    .offload_narrow_rsp_i ( alu_rsp )
  );

  floo_reduction_alu i_alu (
    .clk_i,
    .rst_ni,
    .flush_i          ( 1'b0                            ),
    .alu_req_op1_i    ( {{32{1'b0}}, alu_req.req.operand1} ),
    .alu_req_op2_i    ( {{32{1'b0}}, alu_req.req.operand2} ),
    .alu_req_type_i   ( alu_req.req.op                  ),
    .alu_req_valid_i  ( alu_req.valid                   ),
    .alu_req_ready_o  ( alu_rsp.ready                   ),
    .alu_resp_data_o  ( alu_result                      ),
    .alu_resp_valid_o ( alu_rsp.valid                   ),
    .alu_resp_ready_i ( alu_req.ready                   )
  );
  assign alu_rsp.rsp.result = alu_result[31:0];
endmodule
