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
 * Two wide multicasts from tiles (0,0) and (1,0) to the whole mesh, on routers (0,0) and (1,0)
 */

module tb;
  import floo_pkg::*;
  import noc_tb_pkg::*;

  localparam int unsigned NumPkts = 200;
  localparam int unsigned Beats = 8;

  logic clk, rst_n;
  floo_wide_t [1:0][4:0] wide_in, wide_out;
  floo_rsp_t  [1:0][4:0] rsp_out;
  floo_req_t  [1:0][4:0] req_out;
  logic both;

  initial begin
    clk = 1'b0;
    forever #5ns clk = ~clk;
  end

  int unsigned sent [2];
  // Flits seen on each output of each router
  int unsigned seen [2][5];

  always @(posedge clk) begin
    for (int r = 0; r < 2; r++) begin
      for (int p = 0; p < 5; p++) begin
        if (rst_n && wide_out[r][p].valid && wide_in[r][p].ready) seen[r][p]++;
      end
    end
  end

  for (genvar i = 0; i < 2; i++) begin : gen_router
    router_dut i_dut (
      .clk_i  ( clk ),
      .rst_ni ( rst_n ),
      .id_i   ( '{x: 3'(i), y: 2'd0, port_id: 1'b0} ),
      .req_i  ( '0 ),
      .req_o  ( req_out[i] ),
      .rsp_i  ( '0 ),
      .rsp_o  ( rsp_out[i] ),
      .wide_i ( wide_in[i] ),
      .wide_o ( wide_out[i] )
    );
    // Every output but the link between the two routers always accepts
    logic v_q;
    floo_wide_chan_t f_q;
    always_comb begin
      wide_in[i] = '0;
      for (int p = 0; p < 5; p++) wide_in[i][p].ready = 1'b1;
      if (i == 0) begin
        wide_in[i][East].valid = wide_out[1][West].valid;
        wide_in[i][East].wide  = wide_out[1][West].wide;
        wide_in[i][East].ready = wide_out[1][West].ready;
      end else begin
        wide_in[i][West].valid = wide_out[0][East].valid;
        wide_in[i][West].wide  = wide_out[0][East].wide;
        wide_in[i][West].ready = wide_out[0][East].ready;
      end
      wide_in[i][Eject].valid = v_q;
      wide_in[i][Eject].wide  = f_q;
    end

    initial begin
      v_q = 1'b0;
      f_q = '0;
      sent[i] = 0;
      wait (rst_n);
      for (int k = 0; k < NumPkts; k++) begin
        if (!both) wait (sent[1 - i] + i > k);
        repeat ($urandom_range(0, 9)) @(negedge clk);
        for (int b = 0; b <= Beats; b++) begin
          @(negedge clk);
          f_q = '0;
          f_q.generic.hdr.src_id = '{x: 3'(i), y: 2'd0, port_id: 1'b0};
          f_q.generic.hdr.collective_mask = '{x: 3'd3, y: 2'd3, port_id: 1'b0};
          f_q.generic.hdr.collective_op = Multicast;
          f_q.generic.hdr.axi_ch = (b == 0) ? WideAw : WideW;
          f_q.generic.hdr.last = (b == Beats);
          v_q = 1'b1;
          do @(posedge clk); while (!wide_out[i][Eject].ready);
        end
        @(negedge clk);
        v_q = 1'b0;
        // Serialized: wait until the packet has left both routers
        if (!both) repeat (40) @(negedge clk);
        sent[i]++;
      end
    end
  end

  initial begin
    both = !$test$plusargs("serial");
    rst_n = 1'b0;
    repeat (5) @(negedge clk);
    rst_n = 1'b1;
    fork
      wait (sent[0] == NumPkts && sent[1] == NumPkts);
      #1ms;
    join_any
    if (sent[0] == NumPkts && sent[1] == NumPkts) $display("PASS concurrent=%0b, all multicasts delivered", both);
    else $display("FAIL concurrent=%0b, deadlock after %0d and %0d multicasts of %0d", both, sent[0], sent[1], NumPkts);
    for (int r = 0; r < 2; r++) $display("  router %0d flits N=%0d E=%0d S=%0d W=%0d local=%0d", r, seen[r][0], seen[r][1], seen[r][2], seen[r][3], seen[r][4]);
    $finish;
  end
endmodule
