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
 * Integer sums at router (0,0): a row reduction, then a column one; +mesh drives a whole-mesh sum with three operands
 */

module tb;
  import floo_pkg::*;
  import noc_tb_pkg::*;

  localparam int unsigned NumRounds = 200;

  logic clk, rst_n;
  floo_req_t  [4:0] req_in, req_out;
  floo_rsp_t  [4:0] rsp_out;
  floo_wide_t [4:0] wide_out;

  router_dut i_dut (
    .clk_i  ( clk ),
    .rst_ni ( rst_n ),
    .id_i   ( '0 ),
    .req_i  ( req_in ),
    .req_o  ( req_out ),
    .rsp_i  ( '0 ),
    .rsp_o  ( rsp_out ),
    .wide_i ( '0 ),
    .wide_o ( wide_out )
  );

  initial begin
    clk = 1'b0;
    forever #5ns clk = ~clk;
  end

  localparam id_t RowMask = '{x: 3'd3, y: 2'd0, port_id: 1'b0};
  localparam id_t ColMask = '{x: 3'd0, y: 2'd3, port_id: 1'b0};
  localparam id_t AllMask = '{x: 3'd3, y: 2'd3, port_id: 1'b0};

  task automatic send(int port, id_t src, id_t mask, logic [31:0] data);
    for (int f = 0; f < 2; f++) begin
      floo_req_chan_t flit;
      flit = '0;
      flit.generic.hdr.src_id = src;
      flit.generic.hdr.collective_mask = mask;
      flit.generic.hdr.last = (f == 1);
      flit.generic.hdr.axi_ch = (f == 0) ? NarrowAw : NarrowW;
      flit.generic.hdr.collective_op = (f == 0) ? SeqAW : IntAdd;
      if (f == 1) flit.narrow_w.payload.data = data;
      repeat ($urandom_range(0, 3)) @(negedge clk);
      req_in[port].req = flit;
      req_in[port].valid = 1'b1;
      do @(posedge clk); while (!req_out[port].ready);
      @(negedge clk);
      req_in[port].valid = 1'b0;
    end
  endtask

  int unsigned errors, got;
  logic [31:0] exp_q [$];

  always @(posedge clk) begin
    if (rst_n && req_out[Eject].valid && req_in[Eject].ready && req_out[Eject].req.generic.hdr.axi_ch == NarrowW) begin
      automatic logic [31:0] exp = exp_q.pop_front();
      got <= got + 1;
      if (req_out[Eject].req.narrow_w.payload.data != exp) begin
        errors++;
        if (errors < 4) $display("sum %0d, expected %0d", req_out[Eject].req.narrow_w.payload.data, exp);
      end
    end
  end

  always @(negedge clk) req_in[Eject].ready = ($urandom_range(0, 3) != 0);

  initial begin
    errors = 0; got = 0;
    req_in = '0;
    rst_n = 1'b0;
    repeat (5) @(negedge clk);
    rst_n = 1'b1;
    if ($test$plusargs("mesh")) begin
      exp_q.push_back(32'd7);
      fork
        send(North, '{x: 3'd0, y: 2'd1, port_id: 1'b0}, AllMask, 32'd1);
        send(East,  '{x: 3'd1, y: 2'd0, port_id: 1'b0}, AllMask, 32'd2);
        send(Eject, '0,                                 AllMask, 32'd4);
      join
      repeat (50) @(negedge clk);
      $display("%s whole-mesh sum: results=%0d errors=%0d", (errors == 0 && got == 1) ? "PASS" : "FAIL", got, errors);
      $finish;
    end
    for (int k = 0; k < NumRounds; k++) begin
      exp_q.push_back(32'(10 * k + 3));
      exp_q.push_back(32'(20 * k + 7));
    end
    fork
      for (int k = 0; k < NumRounds; k++) send(East,  '{x: 3'd1, y: 2'd0, port_id: 1'b0}, RowMask, 32'(9 * k + 1));
      for (int k = 0; k < NumRounds; k++) send(North, '{x: 3'd0, y: 2'd1, port_id: 1'b0}, ColMask, 32'(19 * k + 3));
      for (int k = 0; k < NumRounds; k++) begin
        send(Eject, '0, RowMask, 32'(k + 2));
        send(Eject, '0, ColMask, 32'(k + 4));
      end
    join
    repeat (50) @(negedge clk);
    if (errors == 0 && got == 2 * NumRounds) $display("PASS row then column sums: %0d", got);
    else $display("FAIL errors=%0d sums=%0d of %0d", errors, got, 2 * NumRounds);
    $finish;
  end

  initial begin
    #1ms;
    $display("FAIL deadlock: sums=%0d of %0d", got, 2 * NumRounds);
    $finish;
  end
endmodule
