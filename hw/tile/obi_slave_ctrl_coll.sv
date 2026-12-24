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
 * Authors: Carlotta Chiarini, Fondazione Chips-IT
 *          based on obi_slave_ctrl_spatz by Luca Balboni
 *
 * OBI Slave Control Registers for the Collective Generator module
 *
 */

module obi_slave_ctrl_coll
  import magia_tile_pkg::*;
#(
  parameter logic [31:0] BaseAddr = magia_tile_pkg::COLL_CTRL_ADDR_START
) (
  input  logic                clk_i,
  input  logic                rst_ni,

  input  core_obi_data_req_t  obi_req_i,
  output core_obi_data_rsp_t  obi_rsp_o,

  output logic [31:0]         collective_mask_o,
  output logic [3:0]          collective_op_o
);

  localparam int unsigned RegAddrW = magia_coll_ctrl_reg_pkg::MAGIA_COLL_CTRL_REG_MIN_ADDR_WIDTH;

  logic                reg_req;
  logic                reg_we;
  logic [RegAddrW-1:0] reg_addr;
  logic [31:0]         reg_wdata;
  logic [31:0]         reg_biten;
  logic [31:0]         reg_rdata;
  logic                reg_rd_err;
  logic                reg_wr_err;

  magia_coll_ctrl_reg_pkg::magia_coll_ctrl__out_t hw_out;

  obi2reg #(
    .BaseAddr  ( BaseAddr                                         ),
    .RegSize   ( magia_coll_ctrl_reg_pkg::MAGIA_COLL_CTRL_REG_SIZE ),
    .AddrWidth ( RegAddrW                                         )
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

  magia_coll_ctrl_reg i_reg (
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
    .hwif_out             ( hw_out     )
  );

  assign collective_mask_o = hw_out.coll_mask.mask.value;
  assign collective_op_o   = hw_out.coll_op.op.value;

endmodule : obi_slave_ctrl_coll
