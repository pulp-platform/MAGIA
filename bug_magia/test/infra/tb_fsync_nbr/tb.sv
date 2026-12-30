// Neighbour node: two tiles with the ids of fsync_mm_api.h (0/1 neighbour, 2/3 inner tiles of a ring)
module tb;
  typedef struct packed { logic aggr; logic [1:0] id; } sig_t;
  typedef struct packed { logic sync; sig_t sig; } req_t;
  typedef struct packed { logic lvl; logic [1:0] id; } rsig_t;
  typedef struct packed { logic wake; rsig_t sig; logic error; } rsp_t;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  req_t req[2]; rsp_t rsp[2];
  fractal_sync_neighbor #(.fsync_req_t(req_t), .fsync_rsp_t(rsp_t)) i_dut (.clk_i(clk), .rst_ni(rst_n), .req_i(req), .rsp_o(rsp));
  int errs = 0;
  task automatic check(string s, bit ok); if (!ok) begin errs++; $display("ERROR %s", s); end endtask
  task automatic sync(int id0, int id1, int d0, int d1);
    static int wakes = 0; bit err; wakes = 0; err = 0;
    for (int c = 0; c < 12; c++) begin
      @(negedge clk);
      if (rsp[0].wake) begin wakes++; err = rsp[0].error; if (id0 == id1) check("id in the response", rsp[0].sig.id == id0); end
      else check("error without a wake", !rsp[0].error);
      req[0] = (c == d0) ? '{1'b1, '{1'b1, id0[1:0]}} : '0;
      req[1] = (c == d1) ? '{1'b1, '{1'b1, id1[1:0]}} : '0;
    end
    check($sformatf("ids %0d %0d, cycles %0d %0d: %0d wakes, error %b", id0, id1, d0, d1, wakes, err), wakes == 1 && err == (id0 != id1));
  endtask
  initial begin
    req = '{default: '0};
    repeat (3) @(negedge clk); rst_n = 1;
    for (int i = 0; i < 4; i++) for (int j = 0; j < 4; j++) for (int d = 0; d < 5; d++) begin sync(i, j, 0, d); sync(i, j, d, 0); end
    if (errs == 0) $display("PASS"); else $display("%0d errors\nFAIL", errs);
    $finish;
  end
endmodule
