// obi_atop_resolver with the parameters of i_obi_atomics in magia_isle: every requester has aid 0
module tb;
  import magia_tile_pkg::*;
  import obi_pkg::*;

  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;

  core_obi_data_req_t req, mreq;
  core_obi_data_rsp_t rsp, mrsp;
  logic [31:0]        mem [16];
  logic [31:0]        rdata;
  logic               exokay;
  int unsigned        errors = 0;

  obi_atop_resolver #(
    .SbrPortObiCfg(obi_amo_cfg), .MgrPortObiCfg(ObiDefaultConfig),
    .sbr_port_obi_req_t(core_obi_data_req_t), .sbr_port_obi_rsp_t(core_obi_data_rsp_t),
    .mgr_port_obi_a_optional_t(core_data_obi_a_optional_t), .mgr_port_obi_r_optional_t(core_data_obi_r_optional_t),
    .RegisterAmo(RegisterAmo)
  ) i_dut (
    .clk_i(clk), .rst_ni(rst_n), .testmode_i(1'b0),
    .sbr_port_req_i(req), .sbr_port_rsp_o(rsp), .mgr_port_req_o(mreq), .mgr_port_rsp_i(mrsp));

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) mrsp.rvalid <= 1'b0;
    else        mrsp.rvalid <= mreq.req;
    mrsp.r       <= '0;
    mrsp.r.rdata <= mem[mreq.a.addr[5:2]];
    if (mreq.req && mreq.a.we) mem[mreq.a.addr[5:2]] <= mreq.a.wdata;
  end
  assign mrsp.gnt = 1'b1;

  task automatic access(input logic we, input logic [5:0] atop, input logic [31:0] data, input logic [31:0] addr = 32'h10);
    @(negedge clk);
    req.req               = 1'b1;
    req.a                 = '0;
    req.a.addr            = addr;
    req.a.we              = we;
    req.a.be              = '1;
    req.a.wdata           = data;
    req.a.a_optional.atop = atop;
    while (!rsp.gnt) @(negedge clk);
    @(negedge clk);
    req.req = 1'b0;
    while (!rsp.rvalid) @(negedge clk);
    rdata  = rsp.r.rdata;
    exokay = rsp.r.r_optional.exokay;
  endtask

  task automatic check(input string what, input logic [31:0] got, input logic [31:0] exp);
    if (got !== exp) begin
      errors++;
      $display("%s: got %h expected %h", what, got, exp);
    end
  endtask

  initial begin
    req = '0;
    repeat (4) @(negedge clk);
    rst_n = 1;
    // Nobody in between: sc.w succeeds
    access(1'b1, ATOPNONE, 32'h1111);
    access(1'b0, ATOPLR, 32'h0);
    check("lr.w data", rdata, 32'h1111);
    access(1'b1, ATOPSC, 32'h0);
    check("sc.w alone", rdata, 32'h0);
    check("memory", mem[4], 32'h0);
    // Tile A owns the lock and unlocks it, tile B enters the queue between lr.w and sc.w of A
    access(1'b1, ATOPNONE, 32'h1111);
    access(1'b0, ATOPLR, 32'h0);
    access(1'b1, AMOSWAP, 32'h2222);
    check("amoswap data", rdata, 32'h1111);
    access(1'b1, ATOPSC, 32'h0);
    check("sc.w after the amoswap of B (1 = fail)", rdata, 32'h1);
    check("queue tail", mem[4], 32'h2222);
    // Same with a plain store
    access(1'b0, ATOPLR, 32'h0);
    access(1'b1, ATOPNONE, 32'h3333);
    access(1'b1, ATOPSC, 32'h0);
    check("sc.w after a store (1 = fail)", rdata, 32'h1);
    check("memory after a store", mem[4], 32'h3333);
    // Same with a byte store in the middle of the word
    access(1'b0, ATOPLR, 32'h0);
    access(1'b1, ATOPNONE, 32'h6666, 32'h12);
    access(1'b1, ATOPSC, 32'h0);
    check("sc.w after a byte store (1 = fail)", rdata, 32'h1);
    // Writes to other words and reads of the reserved one keep the reservation
    access(1'b0, ATOPLR, 32'h0);
    access(1'b1, ATOPNONE, 32'h4444, 32'h14);
    access(1'b1, AMOADD, 32'h1, 32'h18);
    access(1'b0, ATOPNONE, 32'h0);
    access(1'b1, ATOPSC, 32'h5555);
    check("sc.w after unrelated accesses", rdata, 32'h0);
    check("memory after unrelated accesses", mem[4], 32'h5555);
    if (errors == 0) $display("PASS"); else $display("FAIL: %0d errors", errors);
    $finish;
  end
  initial begin
    #20000 $display("FAIL: timeout");
    $finish;
  end
endmodule
