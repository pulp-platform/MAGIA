`include "axi/typedef.svh"
// Instruction cache of Spatz behind the clock gate of magia_isle.sv, software writes CLK_EN = 0 while Spatz still runs
module tb;
  typedef logic [31:0] addr_t; typedef logic [31:0] data_t; typedef logic [3:0] strb_t; typedef logic [3:0] id_t; typedef logic user_t;
  `AXI_TYPEDEF_ALL(ax, addr_t, id_t, data_t, strb_t, user_t)
  typedef struct packed { logic req; logic [31:0] addr; } obi_req_t;
  typedef struct packed { logic gnt; logic rvalid; } obi_rsp_t;
  logic sys_clk = 0, rst_ni = 0, spatz_clk, spatz_clk_en = 1, test_mode_i = 0;
  always #5 sys_clk = ~sys_clk;
  ax_req_t spatz_icache_axi_req; ax_resp_t spatz_icache_axi_rsp;
  obi_req_t spatz_obi_req; obi_rsp_t spatz_obi_rsp;
  `include "glue.svh"

  logic [31:0] addr, data; logic ready, valid;
  snitch_icache #(.NR_FETCH_PORTS(1), .L0_LINE_COUNT(8), .LINE_WIDTH(256), .LINE_COUNT(32), .WAY_COUNT(2), .FETCH_AW(32), .FETCH_DW(32),
    .FILL_AW(32), .FILL_DW(32), .L1_TAG_SCM(0), .SERIAL_LOOKUP(0), .NUM_AXI_OUTSTANDING(2), .EARLY_LATCH(0), .ISO_CROSSING(0),
    .L0_EARLY_TAG_WIDTH(7), .axi_req_t(ax_req_t), .axi_rsp_t(ax_resp_t)) i_dut (
    .clk_i(spatz_clk), .clk_d2_i(spatz_clk), .rst_ni(rst_ni), .enable_prefetching_i(1'b0), .icache_l0_events_o(), .icache_l1_events_o(),
    .flush_valid_i(1'b0), .flush_ready_o(), .inst_addr_i(addr), .inst_data_o(data), .inst_cacheable_i(addr[12]), .inst_valid_i(valid),
    .inst_ready_o(ready), .inst_error_o(), .sram_cfg_data_i('0), .sram_cfg_tag_i('0), .axi_req_o(spatz_icache_axi_req), .axi_rsp_i(spatz_icache_axi_rsp));

  // Spatz: fetches one word after the other, one data access every few fetches
  int n = 0, errs = 0, n_obi = 0;
  logic obi_open;
  always_ff @(posedge spatz_clk or negedge rst_ni) begin
    if (!rst_ni) begin addr <= 32'hCC001000; valid <= 0; spatz_obi_req <= '0; obi_open <= 0; end
    else begin
      if (!valid) valid <= 1;
      else if (ready) begin
        n++;
        if (data != (addr ^ 32'h5A5A0000)) begin errs++; $display("ERROR addr %h: got %h", addr, data); end
        addr <= {19'h66000, 13'(addr[12:0] + ($urandom_range(3) == 0 ? 13'h64 : 13'h4))};
      end
      if (spatz_obi_req.req && spatz_obi_rsp.gnt) spatz_obi_req.req <= 0;
      else if (!spatz_obi_req.req && !obi_open && $urandom_range(20) == 0) begin spatz_obi_req.req <= 1; obi_open <= 1; end
      if (spatz_obi_rsp.rvalid) begin obi_open <= 0; n_obi++; end
    end
  end

  // Memory and crossbar on the clock of the tile
  typedef struct { logic [31:0] a; int len; int dly; } ar_t;
  ar_t q[$]; int beat = 0, obi_dly = 0;
  always @(negedge sys_clk) begin
    if (!rst_ni) begin spatz_icache_axi_rsp <= '0; spatz_obi_rsp <= '0; end
    else begin
      spatz_icache_axi_rsp.ar_ready <= $urandom_range(3) != 0;
      if (q.size() > 0 && q[0].dly > 0) q[0].dly--;
      else if (q.size() > 0 && !spatz_icache_axi_rsp.r_valid) begin
        spatz_icache_axi_rsp.r_valid <= 1; spatz_icache_axi_rsp.r.last <= beat == q[0].len;
        spatz_icache_axi_rsp.r.data <= (q[0].a + 4*beat) ^ 32'h5A5A0000;
      end
      spatz_obi_rsp.gnt <= $urandom_range(1); spatz_obi_rsp.rvalid <= obi_dly == 1;
      if (obi_dly > 0) obi_dly--;
    end
  end
  always @(posedge sys_clk) if (rst_ni) begin
    if (spatz_icache_axi_req.ar_valid && spatz_icache_axi_rsp.ar_ready)
      q.push_back('{spatz_icache_axi_req.ar.addr, int'(spatz_icache_axi_req.ar.len), $urandom_range(30)});
    if (spatz_icache_axi_rsp.r_valid && spatz_icache_axi_req.r_ready) begin
      if (spatz_icache_axi_rsp.r.last) begin void'(q.pop_front()); beat = 0; end else beat++;
      spatz_icache_axi_rsp.r_valid <= 0;
    end
    if (spatz_obi_req.req && spatz_obi_rsp.gnt) obi_dly = $urandom_range(20, 2);
  end

  int stops = 0, last_n, last_obi, off_edges = 0;
  always @(posedge spatz_clk) if (!spatz_clk_en) off_edges++;
  initial begin
    repeat (4) @(negedge sys_clk); rst_ni = 1;
    while (stops < 300 && errs == 0) begin
      repeat ($urandom_range(80, 40)) @(posedge sys_clk); #1 spatz_clk_en = 0;
      repeat (200) @(posedge sys_clk);
      off_edges = 0; repeat (20) @(posedge sys_clk);
      if (off_edges != 0) begin errs++; $display("ERROR the clock does not stop"); end
      #1 spatz_clk_en = 1; stops++; last_n = n; last_obi = n_obi;
      repeat (800) @(posedge sys_clk);
      if (n == last_n) begin errs++; $display("ERROR stop %0d: Spatz does not fetch any more", stops); end
      if (n_obi == last_obi) begin errs++; $display("ERROR stop %0d: Spatz waits for its data access forever", stops); end
    end
    $display("%0d stops, %0d fetches, %0d data accesses", stops, n, n_obi);
    if (errs == 0) $display("PASS"); else $display("FAIL");
    $finish;
  end
endmodule
