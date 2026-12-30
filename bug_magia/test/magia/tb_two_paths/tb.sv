// The two atomic paths of a tile on one L1 word: tcdm2hci_atomic (Spatz) and i_obi_atomics (everything else)
module tb;
  import magia_tile_pkg::*;
  import reqrsp_pkg::*;
  import obi_pkg::*;

  localparam int unsigned N = 200;

  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;

  spatz_tcdm_req_t    s_req;
  spatz_tcdm_rsp_t    s_rsp;
  core_hci_data_req_t s_hci_req, e_hci_req;
  core_hci_data_rsp_t s_hci_rsp, e_hci_rsp;
  core_obi_data_req_t e_req, e_mreq;
  core_obi_data_rsp_t e_rsp, e_mrsp;
  logic [31:0]        word;

  tcdm2hci_atomic #(.SbrPortObiCfg(obi_amo_cfg), .MgrPortObiCfg(obi_no_amo_cfg)) i_spatz (
    .clk_i(clk), .rst_ni(rst_n), .tcdm_req_i(s_req), .tcdm_rsp_o(s_rsp), .hci_req_o(s_hci_req), .hci_rsp_i(s_hci_rsp));

  obi_atop_resolver #(
    .SbrPortObiCfg(obi_amo_cfg), .MgrPortObiCfg(ObiDefaultConfig),
    .sbr_port_obi_req_t(core_obi_data_req_t), .sbr_port_obi_rsp_t(core_obi_data_rsp_t),
    .mgr_port_obi_a_optional_t(core_data_obi_a_optional_t), .mgr_port_obi_r_optional_t(core_data_obi_r_optional_t),
    .RegisterAmo(RegisterAmo)
  ) i_ext (
    .clk_i(clk), .rst_ni(rst_n), .testmode_i(1'b0),
    .sbr_port_req_i(e_req), .sbr_port_rsp_o(e_rsp), .mgr_port_req_o(e_mreq), .mgr_port_rsp_i(e_mrsp));
  obi2hci_req i_e_req (.obi_req_i(e_mreq), .hci_req_o(e_hci_req));
  hci2obi_rsp i_e_rsp (.hci_rsp_i(e_hci_rsp), .obi_rsp_o(e_mrsp));

  // One bank, one access per cycle, round robin as the HCI
  logic last, sel, s_v, e_v;
  logic [31:0] rdata;
  assign sel = (s_hci_req.req && e_hci_req.req) ? ~last : e_hci_req.req;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      word <= '0; last <= 1'b0; s_v <= 1'b0; e_v <= 1'b0; rdata <= '0;
    end else begin
      s_v   <= s_hci_req.req & ~sel;
      e_v   <= e_hci_req.req & sel;
      rdata <= word;
      if (s_hci_req.req || e_hci_req.req) last <= sel;
      if (s_hci_req.req && !sel && !s_hci_req.wen) word <= s_hci_req.data;
      if (e_hci_req.req &&  sel && !e_hci_req.wen) word <= e_hci_req.data;
    end
  end
  always_comb begin
    s_hci_rsp = '0; s_hci_rsp.gnt = s_hci_req.req & ~sel; s_hci_rsp.r_valid = s_v; s_hci_rsp.r_data = rdata;
    e_hci_rsp = '0; e_hci_rsp.gnt = e_hci_req.req &  sel; e_hci_rsp.r_valid = e_v; e_hci_rsp.r_data = rdata;
  end

  bit s_done = 0, e_done = 0;
  initial begin
    s_req = '0;
    wait (rst_n);
    for (int unsigned i = 0; i < N; i++) begin
      repeat ($urandom_range(12)) @(negedge clk);
      @(negedge clk);
      s_req.q_valid = 1'b1; s_req.q.amo = AMOAdd; s_req.q.data = 32'd1; s_req.q.strb = '1;
      #1 while (!s_rsp.q_ready) begin @(negedge clk); #1; end
      @(negedge clk);
      s_req.q_valid = 1'b0;
      while (!s_rsp.p_valid) @(negedge clk);
    end
    s_done = 1;
  end
  initial begin
    e_req = '0;
    wait (rst_n);
    for (int unsigned i = 0; i < N; i++) begin
      repeat ($urandom_range(12)) @(negedge clk);
      @(negedge clk);
      e_req.req = 1'b1; e_req.a = '0; e_req.a.we = 1'b1; e_req.a.be = '1; e_req.a.wdata = 32'd1;
      e_req.a.a_optional.atop = AMOADD;
      #1 while (!e_rsp.gnt) begin @(negedge clk); #1; end
      @(negedge clk);
      e_req.req = 1'b0;
      while (!e_rsp.rvalid) @(negedge clk);
    end
    e_done = 1;
  end

  initial begin
    repeat (4) @(negedge clk);
    rst_n = 1;
    wait (s_done && e_done);
    repeat (20) @(negedge clk);
    if (word == 2 * N) $display("PASS");
    else $display("FAIL: counter %0d after %0d amoadd.w, %0d updates lost", word, 2 * N, 2 * N - word);
    $finish;
  end
  initial begin
    #400000 $display("FAIL: timeout");
    $finish;
  end
endmodule
