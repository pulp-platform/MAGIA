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
 * Isolates an AXI port that enters the isle. A request already shown to the isle ends there, a later one gets a
 * decode error: axi_isolate alone changes the way of a waiting write, and its data never arrive
 */

module isle_slv_isolate #(
  parameter int unsigned MaxTrans    = 32'd0,
  parameter bit          AtopSupport = 1'b0,
  parameter int unsigned AddrWidth   = 32'd0,
  parameter int unsigned DataWidth   = 32'd0,
  parameter int unsigned IdWidth     = 32'd0,
  parameter int unsigned UserWidth   = 32'd0,
  parameter type         axi_req_t   = logic,
  parameter type         axi_rsp_t   = logic
)(
  input  logic     clk_i,
  input  logic     rst_ni,

  input  logic     isolate_i,
  output logic     isolated_o,

  // From the NoC
  input  axi_req_t slv_req_i,
  output axi_rsp_t slv_rsp_o,
  // To the isle
  output axi_req_t mst_req_o,
  input  axi_rsp_t mst_rsp_i
);

  // Demux ports: 0 isle, 1 decode error
  axi_req_t [1:0] demux_req;
  axi_rsp_t [1:0] demux_rsp;

  // A request keeps its port until it is accepted
  logic aw_error, aw_error_q, aw_wait_d, aw_wait_q;
  logic ar_error, ar_error_q, ar_wait_d, ar_wait_q;
  logic isle_wait;
  logic isolate;
  logic isolated;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      aw_error_q <= 1'b0;
      aw_wait_q  <= 1'b0;
      ar_error_q <= 1'b0;
      ar_wait_q  <= 1'b0;
    end else begin
      aw_error_q <= aw_error;
      aw_wait_q  <= aw_wait_d;
      ar_error_q <= ar_error;
      ar_wait_q  <= ar_wait_d;
    end
  end

  assign aw_error = aw_wait_q ? aw_error_q : isolate_i;
  assign ar_error = ar_wait_q ? ar_error_q : isolate_i;

  assign aw_wait_d = (demux_req[0].aw_valid | demux_req[1].aw_valid) & ~slv_rsp_o.aw_ready;
  assign ar_wait_d = (demux_req[0].ar_valid | demux_req[1].ar_valid) & ~slv_rsp_o.ar_ready;

  // The isle stays connected while a request waits for it
  assign isle_wait  = (aw_wait_q & ~aw_error_q) | (ar_wait_q & ~ar_error_q);
  assign isolate    = isolate_i & ~isle_wait;
  assign isolated_o = isolated & isolate;

  axi_demux_simple #(
    .AxiIdWidth  ( IdWidth     ),
    .AtopSupport ( AtopSupport ),
    .axi_req_t   ( axi_req_t   ),
    .axi_resp_t  ( axi_rsp_t   ),
    .NoMstPorts  ( 2           ),
    .MaxTrans    ( MaxTrans    ),
    .AxiLookBits ( 1           ),
    .UniqueIds   ( 1'b0        )
  ) i_axi_demux (
    .clk_i           ( clk_i     ),
    .rst_ni          ( rst_ni    ),
    .test_i          ( 1'b0      ),
    .slv_req_i       ( slv_req_i ),
    .slv_aw_select_i ( aw_error  ),
    .slv_ar_select_i ( ar_error  ),
    .slv_resp_o      ( slv_rsp_o ),
    .mst_reqs_o      ( demux_req ),
    .mst_resps_i     ( demux_rsp )
  );

  axi_err_slv #(
    .AxiIdWidth ( IdWidth              ),
    .axi_req_t  ( axi_req_t            ),
    .axi_resp_t ( axi_rsp_t            ),
    .Resp       ( axi_pkg::RESP_DECERR ),
    .RespData   ( 'h1501A7ED           ),
    .ATOPs      ( AtopSupport          ),
    .MaxTrans   ( 1                    )
  ) i_axi_err_slv (
    .clk_i      ( clk_i        ),
    .rst_ni     ( rst_ni       ),
    .test_i     ( 1'b0         ),
    .slv_req_i  ( demux_req[1] ),
    .slv_resp_o ( demux_rsp[1] )
  );

  axi_isolate #(
    .NumPending           ( MaxTrans    ),
    .TerminateTransaction ( 1'b0        ),
    .AtopSupport          ( AtopSupport ),
    .AxiAddrWidth         ( AddrWidth   ),
    .AxiDataWidth         ( DataWidth   ),
    .AxiIdWidth           ( IdWidth     ),
    .AxiUserWidth         ( UserWidth   ),
    .axi_req_t            ( axi_req_t   ),
    .axi_resp_t           ( axi_rsp_t   )
  ) i_axi_isolate (
    .clk_i      ( clk_i        ),
    .rst_ni     ( rst_ni       ),
    .slv_req_i  ( demux_req[0] ),
    .slv_resp_o ( demux_rsp[0] ),
    .mst_req_o  ( mst_req_o    ),
    .mst_resp_i ( mst_rsp_i    ),
    .isolate_i  ( isolate      ),
    .isolated_o ( isolated     )
  );

endmodule : isle_slv_isolate
