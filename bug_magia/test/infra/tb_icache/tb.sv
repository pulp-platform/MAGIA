`include "axi/typedef.svh"
// Random fetches on snitch_icache as MAGIA configures it, memory with random latency, cached and uncached regions
module tb;
  parameter int P = 1, L0 = 32, LW = 128, LC = 32, WC = 32, SER = 1, OUTST = 4, EARLY = -1;
  typedef logic [31:0] addr_t; typedef logic [31:0] data_t; typedef logic [3:0] strb_t; typedef logic [3:0] id_t; typedef logic user_t;
  `AXI_TYPEDEF_ALL(ax, addr_t, id_t, data_t, strb_t, user_t)
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  ax_req_t req; ax_resp_t rsp;
  logic [P-1:0][31:0] addr = '0, data; logic [P-1:0] cached = '1, valid = '0, ready, error, flush = '0;
  snitch_icache #(.NR_FETCH_PORTS(P), .L0_LINE_COUNT(L0), .LINE_WIDTH(LW), .LINE_COUNT(LC), .WAY_COUNT(WC), .FETCH_AW(32), .FETCH_DW(32),
    .FILL_AW(32), .FILL_DW(32), .FETCH_PRIORITY(SER), .MERGE_FETCHES(SER), .L1_TAG_SCM(SER), .SERIAL_LOOKUP(SER), .NUM_AXI_OUTSTANDING(OUTST),
    .EARLY_LATCH(0), .ISO_CROSSING(0), .L0_EARLY_TAG_WIDTH(EARLY), .axi_req_t(ax_req_t), .axi_rsp_t(ax_resp_t)) i_dut (
    .clk_i(clk), .clk_d2_i(clk), .rst_ni(rst_n), .enable_prefetching_i(1'b0), .icache_l0_events_o(), .icache_l1_events_o(),
    .flush_valid_i(flush), .flush_ready_o(), .inst_addr_i(addr), .inst_data_o(data), .inst_cacheable_i(cached), .inst_valid_i(valid),
    .inst_ready_o(ready), .inst_error_o(error), .sram_cfg_data_i('0), .sram_cfg_tag_i('0), .axi_req_o(req), .axi_rsp_i(rsp));

  int ver = 0, errs = 0, n = 0, flushes = 0, fmode = 0, nflush = 0;
  function automatic logic [31:0] mem(logic [31:0] a, int v); return (a * 32'h9E3779B1) ^ (v * 32'h01000193); endfunction
  function automatic bit is_err(logic [31:0] a); return a[15:12] == 4'hE; endfunction

  // Memory: requests answered in order, the content is read when the request arrives
  typedef struct { logic [31:0] a; int len; int v; int dly; } ar_t;
  ar_t q[$]; int beat = 0;
  initial begin
    rsp = '0;
    forever begin
      @(negedge clk);
      rsp.ar_ready = $urandom_range(3) != 0;
      if (rsp.r_valid && req.r_ready && rst_n) begin end
      #1;
    end
  end
  always @(posedge clk) begin
    if (rst_n && req.ar_valid && rsp.ar_ready) q.push_back('{req.ar.addr, req.ar.len, ver, $urandom_range(30)});
    if (rst_n && rsp.r_valid && req.r_ready) begin
      if (rsp.r.last) begin void'(q.pop_front()); beat = 0; end else beat++;
      rsp.r_valid <= 0;
    end
  end
  always @(negedge clk) if (rst_n) begin
    if (q.size() > 0 && q[0].dly > 0) q[0].dly--;
    else if (q.size() > 0 && !rsp.r_valid && $urandom_range(3) != 0) begin
      rsp.r_valid <= 1; rsp.r.last <= beat == q[0].len; rsp.r.data <= mem((q[0].a & ~32'h3) + 4*beat, q[0].v);
      rsp.r.resp <= is_err(q[0].a) ? 2'b11 : 2'b00;
    end
  end

  int  wait_c[P]; int exp_v[P]; int n_noerr = 0, stale = 0;
  logic [P-1:0] ready_s; logic [P-1:0][31:0] data_s; logic [P-1:0] error_s;
  always @(posedge clk) begin ready_s <= ready & valid; data_s <= data; error_s <= error; end
  initial begin
    if (!$value$plusargs("flush=%d", fmode)) fmode = 0;
    repeat (4) @(negedge clk); rst_n = 1;
    for (int c = 0; c < 120000 && errs == 0; c++) begin
      @(negedge clk);
      flush = '0;
      for (int p = 0; p < P; p++) begin
        if (valid[p] && ready_s[p]) begin
          n++; wait_c[p] = 0;
          if (is_err(addr[p])) begin if (!error_s[p]) n_noerr++; end
          else if (data_s[p] != mem(addr[p], ver)) begin
            if (data_s[p] == mem(addr[p], ver - 1)) stale++;
            else begin errs++; $display("ERROR cycle %0d port %0d addr %h: got %h, expected %h", c, p, addr[p], data_s[p], mem(addr[p], ver)); end
          end
          valid[p] = 0;
        end else if (valid[p]) begin
          wait_c[p]++;
          if (wait_c[p] == 3000) begin errs++; $display("ERROR port %0d addr %h hangs", p, addr[p]); end
        end
      end
      // fmode 1: no fetch open, as the fence.i of Snitch; fmode 2: at any time
      if (fmode != 0 && c > 200 && $urandom_range(400) == 0 && (fmode == 2 || valid == '0)) begin flush = '1; ver++; nflush++; end
      for (int p = 0; p < P; p++) if (!valid[p] && flush == '0 && $urandom_range(4) != 0) begin
        valid[p] = 1;
        case ($urandom_range(9))
          0: addr[p] = {16'hCC00, $urandom_range(3) == 0 ? 4'hE : 4'(0), 12'($urandom) & 12'hFFC};  // some lines answer with an error
          1: addr[p] = {12'hCC0, 3'($urandom), 17'($urandom) & 17'h1FFC};                            // far, evicts
          2, 3: addr[p] = {20'hCC000, 12'($urandom) & 12'hFFC};
          default: addr[p] = addr[p] + 4;
        endcase
        cached[p] = !(addr[p][11:9] == 3'b101);
      end
    end
    $display("%0d ports, %0d fetches, %0d flushes, %0d with a word older than the flush, %0d fetches of a failed line without error", P, n, nflush, stale, n_noerr);
    if (errs == 0 && stale == 0) $display("PASS"); else $display("FAIL");
    $finish;
  end
endmodule
