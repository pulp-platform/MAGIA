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
 * OBI to PeakRDL register block (passthrough CPU interface): grant at once, answer in the next cycle
 */

module obi2reg
  import magia_tile_pkg::*;
#(
  parameter logic [31:0] BaseAddr  = '0,  // Base address of the register block
  parameter int unsigned RegSize   = 0,   // Bytes taken by the registers, any address above is an error
  parameter int unsigned AddrWidth = 1    // Address width of the register block
) (
  input  logic                 clk_i,
  input  logic                 rst_ni,

  input  core_obi_data_req_t   obi_req_i,
  output core_obi_data_rsp_t   obi_rsp_o,

  output logic                 reg_req_o,
  output logic                 reg_we_o,
  output logic [AddrWidth-1:0] reg_addr_o,
  output logic [31:0]          reg_wdata_o,
  output logic [31:0]          reg_biten_o,
  input  logic [31:0]          reg_rdata_i,
  input  logic                 reg_rd_err_i,
  input  logic                 reg_wr_err_i
);

  logic [31:0] addr_offset;
  logic        addr_valid;

  logic                              rvalid_q;
  logic                              err_d,   err_q;
  logic [31:0]                       rdata_d, rdata_q;
  logic [$bits(obi_req_i.a.aid)-1:0] rid_q;

  // Register blocks decode words, the byte enables select the bytes
  assign addr_offset = {obi_req_i.a.addr[31:2], 2'b00} - BaseAddr;
  assign addr_valid  = (addr_offset < RegSize);

  assign reg_req_o   = obi_req_i.req & addr_valid;
  assign reg_we_o    = obi_req_i.a.we;
  assign reg_addr_o  = addr_offset[AddrWidth-1:0];
  assign reg_wdata_o = obi_req_i.a.wdata;

  for (genvar b = 0; b < 4; b++) begin : gen_biten
    assign reg_biten_o[8*b +: 8] = {8{obi_req_i.a.be[b]}};
  end

  // Every request is granted: a wrong offset faults instead of hanging
  assign err_d   = obi_req_i.req & (~addr_valid | (obi_req_i.a.we ? reg_wr_err_i : reg_rd_err_i));
  assign rdata_d = (reg_req_o & ~obi_req_i.a.we) ? reg_rdata_i : 32'h0;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      rvalid_q <= 1'b0;
      err_q    <= 1'b0;
      rdata_q  <= 32'h0;
      rid_q    <= '0;
    end else begin
      rvalid_q <= obi_req_i.req;
      err_q    <= err_d;
      rdata_q  <= rdata_d;
      rid_q    <= obi_req_i.a.aid;
    end
  end

  assign obi_rsp_o.gnt          = obi_req_i.req;
  assign obi_rsp_o.rvalid       = rvalid_q;
  assign obi_rsp_o.r.rdata      = rdata_q;
  assign obi_rsp_o.r.rid        = rid_q;
  assign obi_rsp_o.r.err        = err_q;
  assign obi_rsp_o.r.r_optional = '0;

`ifndef SYNTHESIS
  assert property (@(posedge clk_i) disable iff (!rst_ni) !err_d)
    else $fatal(1, "obi2reg: access to unmapped control register 0x%08x", obi_req_i.a.addr);
`endif

endmodule : obi2reg
