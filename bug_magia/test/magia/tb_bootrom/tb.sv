// Line refill of the Spatz i-cache: a burst read of the boot ROM
module tb;
  import magia_tile_pkg::*;

  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;

  magia_pkg::axi_xbar_mst_req_t req;
  magia_pkg::axi_xbar_mst_rsp_t rsp;
  reg_dma_req_t reg_req;
  reg_dma_rsp_t reg_rsp;
  int unsigned  errors = 0;

  axi_to_reg_v2 #(
    .AxiAddrWidth(magia_pkg::ADDR_W), .AxiDataWidth(magia_pkg::DATA_W), .AxiIdWidth(magia_pkg::AXI_NOC_ID_W),
    .AxiUserWidth(magia_pkg::AXI_NOC_U_W), .RegDataWidth(magia_pkg::DATA_W),
    .axi_req_t(magia_pkg::axi_xbar_mst_req_t), .axi_rsp_t(magia_pkg::axi_xbar_mst_rsp_t),
    .reg_req_t(reg_dma_req_t), .reg_rsp_t(reg_dma_rsp_t)
  ) i_bridge (
    .clk_i(clk), .rst_ni(rst_n), .axi_req_i(req), .axi_rsp_o(rsp), .reg_req_o(reg_req), .reg_rsp_i(reg_rsp),
    .reg_id_o(), .busy_o());

  // ROM and ready logic cut out of magia_isle.sv by run.sh
  wire sys_clk = clk;
  wire rst_ni  = rst_n;
  reg_dma_req_t bootrom_reg_req;
  reg_dma_rsp_t bootrom_reg_rsp;
  assign bootrom_reg_req = reg_req;
  assign reg_rsp         = bootrom_reg_rsp;
  `include "glue.svh"

  task automatic burst(input logic [31:0] addr, input int unsigned beats, input bit stall);
    int unsigned b;
    b = 0;
    @(negedge clk);
    req.ar_valid = 1'b1; req.ar.addr = addr; req.ar.len = 8'(beats - 1); req.ar.size = 3'd2; req.ar.burst = 2'b01;
    #1 while (!rsp.ar_ready) begin @(negedge clk); #1; end
    @(negedge clk);
    req.ar_valid = 1'b0;
    while (b < beats) begin
      req.r_ready = stall ? 1'($urandom) : 1'b1;
      #1;
      if (rsp.r_valid && req.r_ready) begin
        if (rsp.r.data !== i_spatz_bootrom.mem[2'((addr[7:0] >> 2) + b)]) begin
          errors++;
          if (errors < 6) $display("word %0d: got %h expected %h", (addr[7:0] >> 2) + b, rsp.r.data, i_spatz_bootrom.mem[2'((addr[7:0] >> 2) + b)]);
        end
        b++;
      end
      @(negedge clk);
    end
  endtask

  initial begin
    req = '0;
    repeat (4) @(negedge clk);
    rst_n = 1;
    for (int unsigned k = 0; k < 20; k++) begin
      burst(SPATZ_BOOT_ADDR, 4, k[0]);
      burst(SPATZ_BOOT_ADDR, 8, k[0]);
      burst(SPATZ_BOOT_ADDR + 4 * (k % 8), 1, k[0]);
    end
    if (errors == 0) $display("PASS"); else $display("FAIL: %0d wrong words", errors);
    $finish;
  end
  initial begin
    #200000 $display("FAIL: timeout");
    $finish;
  end
endmodule
