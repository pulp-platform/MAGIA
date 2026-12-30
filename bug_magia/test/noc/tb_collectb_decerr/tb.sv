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
 * B responses of a narrow multicast joined in router (1,1), one destination answers with an error
 */

module tb;
  import floo_pkg::*;
  import noc_tb_pkg::*;

  logic clk, rst_n;
  floo_rsp_t  [4:0] rsp_in, rsp_out;
  floo_req_t  [4:0] req_out;
  floo_wide_t [4:0] wide_out;

  router_dut i_dut (
    .clk_i  ( clk ),
    .rst_ni ( rst_n ),
    .id_i   ( '{x: 3'd1, y: 2'd1, port_id: 1'b0} ),
    .req_i  ( '0 ),
    .req_o  ( req_out ),
    .rsp_i  ( rsp_in ),
    .rsp_o  ( rsp_out ),
    .wide_i ( '0 ),
    .wide_o ( wide_out )
  );

  initial begin
    clk = 1'b0;
    forever #5ns clk = ~clk;
  end

  function automatic floo_rsp_chan_t b_flit(id_t src, axi_pkg::resp_t resp);
    floo_rsp_chan_t flit;
    flit = '0;
    flit.generic.hdr.dst_id = '{x: 3'd1, y: 2'd0, port_id: 1'b0};
    flit.generic.hdr.src_id = src;
    flit.generic.hdr.collective_mask = '{x: 3'd0, y: 2'd3, port_id: 1'b0};
    flit.generic.hdr.last = 1'b1;
    flit.generic.hdr.axi_ch = NarrowB;
    flit.generic.hdr.collective_op = CollectB;
    flit.narrow_b.payload.resp = resp;
    return flit;
  endfunction

  int unsigned errors;

  task automatic check(axi_pkg::resp_t from_north, axi_pkg::resp_t from_eject, logic exp_err);
    @(negedge clk);
    rsp_in[North].rsp = b_flit('{x: 3'd1, y: 2'd2, port_id: 1'b0}, from_north);
    rsp_in[Eject].rsp = b_flit('{x: 3'd1, y: 2'd1, port_id: 1'b0}, from_eject);
    rsp_in[North].valid = 1'b1;
    rsp_in[Eject].valid = 1'b1;
    @(negedge clk);
    rsp_in[North].valid = 1'b0;
    rsp_in[Eject].valid = 1'b0;
    while (!rsp_out[South].valid) @(negedge clk);
    if (rsp_out[South].rsp.narrow_b.payload.resp[1] != exp_err) begin
      errors++;
      $display("north %0d, local %0d: collected resp %0d", from_north, from_eject, rsp_out[South].rsp.narrow_b.payload.resp);
    end
    @(negedge clk);
  endtask

  initial begin
    errors = 0;
    rsp_in = '0;
    for (int i = 0; i < 5; i++) rsp_in[i].ready = 1'b1;
    rst_n = 1'b0;
    repeat (5) @(negedge clk);
    rst_n = 1'b1;
    check(axi_pkg::RESP_OKAY,   axi_pkg::RESP_OKAY,   1'b0);
    check(axi_pkg::RESP_SLVERR, axi_pkg::RESP_OKAY,   1'b1);
    check(axi_pkg::RESP_OKAY,   axi_pkg::RESP_SLVERR, 1'b1);
    check(axi_pkg::RESP_DECERR, axi_pkg::RESP_OKAY,   1'b1);
    check(axi_pkg::RESP_OKAY,   axi_pkg::RESP_DECERR, 1'b1);
    if (errors == 0) $display("PASS");
    else $display("FAIL errors=%0d", errors);
    $finish;
  end

  initial begin
    #100us;
    $display("FAIL timeout");
    $finish;
  end
endmodule
