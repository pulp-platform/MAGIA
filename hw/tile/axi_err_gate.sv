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
 * Passes AXI transactions unchanged, or answers them with a decode error when the caller marks their address
 */

module axi_err_gate #(
  parameter int unsigned AxiIdWidth  = 0,
  parameter int unsigned AxiLookBits = AxiIdWidth,  // ID bits that keep the responses in order
  parameter int unsigned MaxTrans    = 1,           // Outstanding transactions for each ID
  parameter bit          ATOPs       = 1'b1,
  parameter type         axi_req_t   = logic,
  parameter type         axi_rsp_t   = logic
) (
  input  logic     clk_i,
  input  logic     rst_ni,
  input  logic     test_mode_i,

  // Decode of the address on the AW and AR channels
  input  logic     aw_err_i,
  input  logic     ar_err_i,

  input  axi_req_t slv_req_i,
  output axi_rsp_t slv_rsp_o,

  output axi_req_t mst_req_o,
  input  axi_rsp_t mst_rsp_i
);

  // Demux ports: 0 passes, 1 answers with the error
  axi_req_t [1:0] demux_req;
  axi_rsp_t [1:0] demux_rsp;

  axi_demux_simple #(
    .AxiIdWidth  ( AxiIdWidth  ),
    .AtopSupport ( ATOPs       ),
    .axi_req_t   ( axi_req_t   ),
    .axi_resp_t  ( axi_rsp_t   ),
    .NoMstPorts  ( 2           ),
    .MaxTrans    ( MaxTrans    ),
    .AxiLookBits ( AxiLookBits ),
    .UniqueIds   ( 1'b0        )
  ) i_axi_demux (
    .clk_i           ( clk_i       ),
    .rst_ni          ( rst_ni      ),
    .test_i          ( test_mode_i ),
    .slv_req_i       ( slv_req_i   ),
    .slv_aw_select_i ( aw_err_i    ),
    .slv_ar_select_i ( ar_err_i    ),
    .slv_resp_o      ( slv_rsp_o   ),
    .mst_reqs_o      ( demux_req   ),
    .mst_resps_i     ( demux_rsp   )
  );

  assign mst_req_o    = demux_req[0];
  assign demux_rsp[0] = mst_rsp_i;

  axi_err_slv #(
    .AxiIdWidth ( AxiIdWidth           ),
    .axi_req_t  ( axi_req_t            ),
    .axi_resp_t ( axi_rsp_t            ),
    .Resp       ( axi_pkg::RESP_DECERR ),
    .ATOPs      ( ATOPs                ),
    .MaxTrans   ( 1                    )
  ) i_axi_err_slv (
    .clk_i      ( clk_i        ),
    .rst_ni     ( rst_ni       ),
    .test_i     ( test_mode_i  ),
    .slv_req_i  ( demux_req[1] ),
    .slv_resp_o ( demux_rsp[1] )
  );

endmodule : axi_err_gate
