// tcdm2hci_atomic as in spatz_cc_wrapper on an L1 model that answers one cycle after the grant
module tb;
  import magia_tile_pkg::*;
  import reqrsp_pkg::*;

  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;

  spatz_tcdm_req_t    req;
  spatz_tcdm_rsp_t    rsp;
  core_hci_data_req_t hci_req;
  core_hci_data_rsp_t hci_rsp;
  logic [31:0]        mem [16];
  logic [31:0]        rdata;
  int unsigned        errors = 0;

  tcdm2hci_atomic #(.SbrPortObiCfg(obi_amo_cfg), .MgrPortObiCfg(obi_no_amo_cfg)) i_dut (
    .clk_i(clk), .rst_ni(rst_n), .tcdm_req_i(req), .tcdm_rsp_o(rsp), .hci_req_o(hci_req), .hci_rsp_i(hci_rsp));

  logic        rvalid_q;
  logic [31:0] rdata_q;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) rvalid_q <= 1'b0;
    else        rvalid_q <= hci_req.req;
    if (hci_req.req && hci_req.wen)  rdata_q <= mem[hci_req.add[5:2]];
    if (hci_req.req && !hci_req.wen) mem[hci_req.add[5:2]] <= hci_req.data;
  end
  always_comb begin
    hci_rsp         = '0;
    hci_rsp.gnt     = 1'b1;
    hci_rsp.r_valid = rvalid_q;
    hci_rsp.r_data  = rdata_q;
  end

  task automatic access(input logic [31:0] addr, input logic write, input amo_op_e amo, input logic [31:0] data);
    @(negedge clk);
    req.q_valid = 1'b1;
    req.q.addr  = $bits(req.q.addr)'(addr);
    req.q.write = write;
    req.q.amo   = amo;
    req.q.data  = data;
    req.q.strb  = '1;
    while (!rsp.q_ready) @(negedge clk);
    @(negedge clk);
    req.q_valid = 1'b0;
    while (!rsp.p_valid) @(negedge clk);
    rdata = rsp.p.data;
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
    access(32'h10, 1'b1, AMONone, 32'hcafe_0001);
    access(32'h10, 1'b0, AMOLR, 32'h0);
    check("lr.w data", rdata, 32'hcafe_0001);
    repeat (4) @(negedge clk);
    check("memory after lr.w", mem[4], 32'hcafe_0001);
    access(32'h10, 1'b0, AMOSC, 32'hcafe_0002);
    check("sc.w result", rdata, 32'h0);
    access(32'h10, 1'b0, AMOAdd, 32'h1);
    check("amoadd.w data", rdata, 32'hcafe_0002);
    access(32'h10, 1'b0, AMONone, 32'h0);
    check("final value", rdata, 32'hcafe_0003);
    access(32'h10, 1'b0, AMOSC, 32'h0);
    check("sc.w without lr.w", rdata, 32'h1);
    check("memory after failed sc.w", mem[4], 32'hcafe_0003);
    if (errors == 0) $display("PASS"); else $display("FAIL: %0d errors", errors);
    $finish;
  end
  initial begin
    #20000 $display("FAIL: timeout");
    $finish;
  end
endmodule
