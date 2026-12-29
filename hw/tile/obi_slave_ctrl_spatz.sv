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
 * Authors: Luca Balboni <luca.balboni10@studio.unibo.it>
 *
 * OBI Slave Control Registers for Spatz Core Complex
 *
 */

module obi_slave_ctrl_spatz
  import magia_tile_pkg::*;
#(
  parameter logic [31:0] BaseAddr = magia_tile_pkg::SPATZ_CTRL_ADDR_START
) (
  input  logic                clk_i,
  input  logic                rst_ni,

  input  core_obi_data_req_t  obi_req_i,
  output core_obi_data_rsp_t  obi_rsp_o,

  // Boot from the tile control: the rising edge loads the entry point and enables the clock, if it is off
  input  logic                fetch_en_i,
  input  logic [31:0]         boot_addr_i,

  output logic                clk_en_o,
  output logic                start_o,
  output logic                done_o     // 1-cycle pulse on a DONE write
);

  localparam int unsigned RegAddrW = magia_spatz_ctrl_reg_pkg::MAGIA_SPATZ_CTRL_REG_MIN_ADDR_WIDTH;

  logic                reg_req;
  logic                reg_we;
  logic [RegAddrW-1:0] reg_addr;
  logic [31:0]         reg_wdata;
  logic [31:0]         reg_biten;
  logic [31:0]         reg_rdata;
  logic                reg_rd_err;
  logic                reg_wr_err;

  magia_spatz_ctrl_reg_pkg::magia_spatz_ctrl__in_t  hw_in;
  magia_spatz_ctrl_reg_pkg::magia_spatz_ctrl__out_t hw_out;

  logic fetch_en_q;
  logic boot;

  obi2reg #(
    .BaseAddr  ( BaseAddr                                           ),
    .RegSize   ( magia_spatz_ctrl_reg_pkg::MAGIA_SPATZ_CTRL_REG_SIZE ),
    .AddrWidth ( RegAddrW                                           )
  ) i_obi2reg (
    .clk_i        ( clk_i      ),
    .rst_ni       ( rst_ni     ),
    .obi_req_i    ( obi_req_i  ),
    .obi_rsp_o    ( obi_rsp_o  ),
    .reg_req_o    ( reg_req    ),
    .reg_we_o     ( reg_we     ),
    .reg_addr_o   ( reg_addr   ),
    .reg_wdata_o  ( reg_wdata  ),
    .reg_biten_o  ( reg_biten  ),
    .reg_rdata_i  ( reg_rdata  ),
    .reg_rd_err_i ( reg_rd_err ),
    .reg_wr_err_i ( reg_wr_err )
  );

  magia_spatz_ctrl_reg i_reg (
    .clk                  ( clk_i      ),
    .arst_n               ( rst_ni     ),
    .s_cpuif_req          ( reg_req    ),
    .s_cpuif_req_is_wr    ( reg_we     ),
    .s_cpuif_addr         ( reg_addr   ),
    .s_cpuif_wr_data      ( reg_wdata  ),
    .s_cpuif_wr_biten     ( reg_biten  ),
    // The block never stalls and answers in the cycle of the request
    .s_cpuif_req_stall_wr (            ),
    .s_cpuif_req_stall_rd (            ),
    .s_cpuif_rd_ack       (            ),
    .s_cpuif_rd_err       ( reg_rd_err ),
    .s_cpuif_rd_data      ( reg_rdata  ),
    .s_cpuif_wr_ack       (            ),
    .s_cpuif_wr_err       ( reg_wr_err ),
    .hwif_in              ( hw_in      ),
    .hwif_out             ( hw_out     )
  );

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      fetch_en_q <= 1'b0;
    end else begin
      fetch_en_q <= fetch_en_i;
    end
  end

  assign boot = fetch_en_i & ~fetch_en_q & ~hw_out.clk_en.en.value;

  assign hw_in.taskbin.addr.we   = boot;
  assign hw_in.taskbin.addr.next = boot_addr_i;
  assign hw_in.clk_en.en.we      = boot;
  assign hw_in.clk_en.en.next    = 1'b1;

  assign clk_en_o = hw_out.clk_en.en.value;
  assign start_o  = hw_out.start.start.value;
  assign done_o   = hw_out.done.done.value;

endmodule : obi_slave_ctrl_spatz
