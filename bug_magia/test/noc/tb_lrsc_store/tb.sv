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
 * LR, a store or AMO of another requester with the same ID, then SC: the SC has to fail
 */

`include "obi/typedef.svh"

module tb;
  localparam obi_pkg::obi_optional_cfg_t OptCfg = obi_pkg::obi_all_optional_config(1, 1, 1, 1, 1, 1);
  localparam obi_pkg::obi_cfg_t AmoCfg = obi_pkg::obi_default_cfg(32, 32, 1, OptCfg);
  `OBI_TYPEDEF_ALL_A_OPTIONAL(a_opt_t, 1, 1, 1, 1)
  `OBI_TYPEDEF_ALL_R_OPTIONAL(r_opt_t, 1, 1)
  `OBI_TYPEDEF_A_CHAN_T(a_chan_t, 32, 32, 1, a_opt_t)
  `OBI_TYPEDEF_R_CHAN_T(r_chan_t, 32, 1, r_opt_t)
  `OBI_TYPEDEF_DEFAULT_REQ_T(req_t, a_chan_t)
  `OBI_TYPEDEF_RSP_T(rsp_t, r_chan_t)

  logic clk, rst_n;
  req_t req, mreq;
  rsp_t rsp, mrsp;

  // Parameters of i_obi_atomics in hw/tile/magia_isle.sv
  obi_atop_resolver #(
    .SbrPortObiCfg             ( AmoCfg                    ),
    .MgrPortObiCfg             ( obi_pkg::ObiDefaultConfig ),
    .sbr_port_obi_req_t        ( req_t                     ),
    .sbr_port_obi_rsp_t        ( rsp_t                     ),
    .mgr_port_obi_a_optional_t ( a_opt_t                   ),
    .mgr_port_obi_r_optional_t ( r_opt_t                   ),
    .RegisterAmo               ( 1'b1                      )
  ) i_dut (
    .clk_i          ( clk  ),
    .rst_ni         ( rst_n ),
    .testmode_i     ( 1'b0 ),
    .sbr_port_req_i ( req  ),
    .sbr_port_rsp_o ( rsp  ),
    .mgr_port_req_o ( mreq ),
    .mgr_port_rsp_i ( mrsp )
  );

  initial begin
    clk = 1'b0;
    forever #5ns clk = ~clk;
  end

  // L1 bank: one cycle of latency
  logic [31:0] mem [16];
  always @(posedge clk) begin
    mrsp.rvalid <= rst_n & mreq.req;
    mrsp.r <= '0;
    mrsp.r.rdata <= mem[mreq.a.addr[5:2]];
    if (rst_n && mreq.req && mreq.a.we) begin
      for (int b = 0; b < 4; b++) if (mreq.a.be[b]) mem[mreq.a.addr[5:2]][8*b +: 8] <= mreq.a.wdata[8*b +: 8];
    end
  end
  assign mrsp.gnt = 1'b1;

  task automatic access(obi_pkg::obi_atop_e op, logic we, logic [31:0] addr, logic [31:0] data, logic [3:0] be,
                        output logic [31:0] rdata, output logic exokay);
    @(negedge clk);
    req = '0;
    req.req = 1'b1;
    req.a.addr = addr;
    req.a.we = we;
    req.a.be = be;
    req.a.wdata = data;
    req.a.a_optional.atop = op;
    do @(posedge clk); while (!rsp.gnt);
    @(negedge clk);
    req.req = 1'b0;
    while (!rsp.rvalid) @(negedge clk);
    rdata = rsp.r.rdata;
    exokay = rsp.r.r_optional.exokay;
  endtask

  int unsigned errors;
  logic [31:0] lr, rd;
  logic ok;

  // kind 0: no write in between, 1: word store, 2: AMOADD, 3: byte store, 4: store to another word
  task automatic round(int kind);
    logic exp_ok;
    logic [31:0] exp_mem;
    mem[1] = 32'd10;
    access(obi_pkg::ATOPLR, 1'b0, 32'h4, '0, 4'hf, lr, ok);
    exp_mem = 32'd11;
    exp_ok = 1'b1;
    case (kind)
      1: begin access(obi_pkg::ATOPNONE, 1'b1, 32'h4, 32'd100, 4'hf, rd, ok); exp_ok = 1'b0; exp_mem = 32'd100; end
      2: begin access(obi_pkg::AMOADD, 1'b1, 32'h4, 32'd5, 4'hf, rd, ok); exp_ok = 1'b0; exp_mem = 32'd15; end
      3: begin access(obi_pkg::ATOPNONE, 1'b1, 32'h5, 32'h200, 4'h2, rd, ok); exp_ok = 1'b0; exp_mem = 32'h20a; end
      4: access(obi_pkg::ATOPNONE, 1'b1, 32'h8, 32'd1, 4'hf, rd, ok);
      default: ;
    endcase
    access(obi_pkg::ATOPSC, 1'b1, 32'h4, lr + 1, 4'hf, rd, ok);
    repeat (3) @(negedge clk);
    if (ok != exp_ok || rd != 32'(!exp_ok) || mem[1] != exp_mem) begin
      errors++;
      $display("kind %0d: SC result %0d exokay %0b mem %0d, expected exokay %0b mem %0d", kind, rd, ok, mem[1], exp_ok, exp_mem);
    end
  endtask

  initial begin
    errors = 0;
    req = '0;
    rst_n = 1'b0;
    repeat (3) @(negedge clk);
    rst_n = 1'b1;
    for (int r = 0; r < 3; r++) for (int k = 0; k < 5; k++) round(k);
    $display("%s errors=%0d", errors == 0 ? "PASS" : "FAIL", errors);
    $finish;
  end

  initial begin
    #100us;
    $display("FAIL timeout");
    $finish;
  end
endmodule
