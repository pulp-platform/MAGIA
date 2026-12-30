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
 * Column barrier and unicast stores through the South port of router (1,1)
 */

module tb;
  import floo_pkg::*;
  import noc_tb_pkg::*;

  localparam int unsigned NumPkts = 2000;

  logic clk, rst_n;
  floo_req_t [4:0] req_in, req_out;
  floo_rsp_t [4:0] rsp_out;
  floo_wide_t [4:0] wide_out;

  router_dut i_dut (
    .clk_i  ( clk ),
    .rst_ni ( rst_n ),
    .id_i   ( '{x: 3'd1, y: 2'd1, port_id: 1'b0} ),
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

  // Packet k of a source writes data k<<1|1 to address k*4
  task automatic send(int port, id_t src, id_t dst, id_t mask, collect_op_t op_aw, collect_op_t op_w);
    for (int k = 0; k < NumPkts; k++) begin
      for (int f = 0; f < 2; f++) begin
        floo_req_chan_t flit;
        flit = '0;
        flit.generic.hdr.dst_id = dst;
        flit.generic.hdr.src_id = src;
        flit.generic.hdr.collective_mask = mask;
        flit.generic.hdr.last = (f == 1);
        flit.generic.hdr.axi_ch = (f == 0) ? NarrowAw : NarrowW;
        flit.generic.hdr.collective_op = (f == 0) ? op_aw : op_w;
        if (f == 0) flit.narrow_aw.payload.addr = 32'(k * 4);
        else begin
          flit.narrow_w.payload.data = 32'((k << 1) | 1);
          flit.narrow_w.payload.last = 1'b1;
        end
        repeat ($urandom_range(0, 3)) @(negedge clk);
        req_in[port].req = flit;
        req_in[port].valid = 1'b1;
        do @(posedge clk); while (!req_out[port].ready);
        @(negedge clk);
        req_in[port].valid = 1'b0;
      end
    end
  endtask

  int unsigned errors, got_uni, got_bar;
  logic in_pkt;
  logic aw_bar;
  logic [31:0] aw_addr;

  always @(posedge clk) begin
    if (rst_n && req_out[South].valid && req_in[South].ready) begin
      automatic hdr_t h = req_out[South].req.generic.hdr;
      automatic logic bar = h.collective_op != Unicast;
      if (h.axi_ch == NarrowAw) begin
        if (in_pkt) begin
          errors++;
          if (errors < 4) $display("%0t: AW (barrier=%0b) inside an open packet (barrier=%0b)", $time, bar, aw_bar);
        end
        in_pkt <= 1'b1;
        aw_bar <= bar;
        aw_addr <= req_out[South].req.narrow_aw.payload.addr;
      end else begin
        if (!in_pkt || bar != aw_bar || (req_out[South].req.narrow_w.payload.data >> 1) != (aw_addr >> 2)) begin
          errors++;
          if (errors < 4) $display("%0t: W data %0h follows AW addr %0h", $time, req_out[South].req.narrow_w.payload.data, aw_addr);
        end
        in_pkt <= 1'b0;
        if (bar) got_bar <= got_bar + 1;
        else got_uni <= got_uni + 1;
      end
    end
  end

  always @(negedge clk) req_in[South].ready = ($urandom_range(0, 3) != 0);

  initial begin
    errors = 0; got_uni = 0; got_bar = 0; in_pkt = 1'b0; aw_bar = 1'b0; aw_addr = '0;
    req_in = '0;
    rst_n = 1'b0;
    repeat (5) @(negedge clk);
    rst_n = 1'b1;
    fork
      send(West,  '{x: 3'd0, y: 2'd1, port_id: 1'b0}, '{x: 3'd1, y: 2'd0, port_id: 1'b0}, '0, Unicast, Unicast);
      send(North, '{x: 3'd1, y: 2'd2, port_id: 1'b0}, '{x: 3'd1, y: 2'd0, port_id: 1'b0},
           '{x: 3'd0, y: 2'd3, port_id: 1'b0}, SelectAW, LsbAnd);
      send(Eject, '{x: 3'd1, y: 2'd1, port_id: 1'b0}, '{x: 3'd1, y: 2'd0, port_id: 1'b0},
           '{x: 3'd0, y: 2'd3, port_id: 1'b0}, SelectAW, LsbAnd);
    join
    repeat (50) @(negedge clk);
    if (errors == 0 && got_uni == NumPkts && got_bar == NumPkts) $display("PASS unicast=%0d barrier=%0d", got_uni, got_bar);
    else $display("FAIL errors=%0d unicast=%0d barrier=%0d of %0d", errors, got_uni, got_bar, NumPkts);
    $finish;
  end

  initial begin
    #2ms;
    $display("FAIL timeout: unicast=%0d barrier=%0d of %0d", got_uni, got_bar, NumPkts);
    $finish;
  end
endmodule
