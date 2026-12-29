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
 * Authors: Niccolò Giuliani, Fondazione Chips-IT
 */

module obi_slave_ctrl_cluster
  import magia_tile_pkg::*;
#(
  parameter magia_tile_pkg::magia_tile_cfg_t TileCfg  = magia_tile_pkg::MagiaTileDefaultCfg,
  parameter logic [31:0]                     BaseAddr = magia_tile_pkg::CLUSTER_CTRL_ADDR_START,
  localparam int unsigned                    NumCores = TileCfg.Cluster.NumCores
) (
  input  logic                clk_i,
  input  logic                rst_ni,

  input  core_obi_data_req_t  obi_req_i,
  output core_obi_data_rsp_t  obi_rsp_o,

  // Boot from the tile control: the rising edge loads the boot address and enables the fetch, if it never was
  input  logic                fetch_en_i,
  input  logic [31:0]         boot_addr_i,

  // Control outputs to the cluster cores
  output logic [31:0]         boot_addr_o [NumCores-1:0],
  output logic [NumCores-1:0] fetch_en_o,   // Broadcast
  output logic                started_o,    // The cores were started, sticky like their fetch enable
  output logic                done_o,       // 1-cycle pulse on a DONE write
  output logic                start_irq_o   // 1-cycle pulse on a nonzero START write, to the Event Unit of core 0
);

  localparam int unsigned RegAddrW = magia_cluster_ctrl_reg_pkg::MAGIA_CLUSTER_CTRL_REG_MIN_ADDR_WIDTH;

  logic                reg_req;
  logic                reg_we;
  logic [RegAddrW-1:0] reg_addr;
  logic [31:0]         reg_wdata;
  logic [31:0]         reg_biten;
  logic [31:0]         reg_rdata;
  logic                reg_rd_err;
  logic                reg_wr_err;

  magia_cluster_ctrl_reg_pkg::magia_cluster_ctrl__in_t  hw_in;
  magia_cluster_ctrl_reg_pkg::magia_cluster_ctrl__out_t hw_out;

  // READY: every core writes it once after its boot
  localparam int unsigned CntW = gen_idx_width(NumCores) + 1;

  logic [CntW-1:0] ready_cnt_d, ready_cnt_q;
  logic            start_we_q;
  logic            fetch_en_q;
  logic            started_q;
  logic            boot;

  obi2reg #(
    .BaseAddr  ( BaseAddr                                               ),
    .RegSize   ( magia_cluster_ctrl_reg_pkg::MAGIA_CLUSTER_CTRL_REG_SIZE ),
    .AddrWidth ( RegAddrW                                               )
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

  magia_cluster_ctrl_reg i_reg (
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

  always_comb begin
    ready_cnt_d = ready_cnt_q;
    if ((hw_out.fetch_en.en.swmod || boot) && !started_o) begin
      ready_cnt_d = '0;
    end else if (hw_out.ready.ready.swmod && (ready_cnt_q < CntW'(NumCores))) begin
      ready_cnt_d = ready_cnt_q + CntW'(1);
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      ready_cnt_q <= '0;
      start_we_q  <= 1'b0;
      fetch_en_q  <= 1'b0;
      started_q   <= 1'b0;
    end else begin
      ready_cnt_q <= ready_cnt_d;
      start_we_q  <= hw_out.start.start.swmod;
      fetch_en_q  <= fetch_en_i;
      started_q   <= started_o;
    end
  end

  assign hw_in.ready.ready.next = (ready_cnt_d == CntW'(NumCores));

  assign started_o = started_q | (|hw_out.fetch_en.en.value);
  assign boot      = fetch_en_i & ~fetch_en_q & ~started_o;

  assign hw_in.binary.addr.we   = boot;
  assign hw_in.binary.addr.next = boot_addr_i;
  assign hw_in.fetch_en.en.we   = boot;
  assign hw_in.fetch_en.en.next = 32'h1;

  assign fetch_en_o  = {NumCores{|hw_out.fetch_en.en.value}};
  assign done_o      = hw_out.done.done.value;
  assign start_irq_o = start_we_q & (|hw_out.start.start.value);

  // All cores share the entry point of the cluster binary
  for (genvar i = 0; i < NumCores; i++) begin : gen_boot_addr
    assign boot_addr_o[i] = hw_out.binary.addr.value;
  end

endmodule : obi_slave_ctrl_cluster
