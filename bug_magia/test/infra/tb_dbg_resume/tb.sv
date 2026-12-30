// dm_top as MAGIA uses it (12 harts, 32-bit bus), harts modelled on the loop of debug_rom.S
module tb;
  localparam int unsigned NrHarts = 12;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;

  logic [NrHarts-1:0] debug_req;
  logic        req = 0, we = 0;
  logic [31:0] addr = 0, wdata = 0, rdata;
  logic        dmi_valid = 0, dmi_ready, rsp_valid;
  dm::dmi_req_t  dmi_req = '0;
  dm::dmi_resp_t dmi_rsp;

  dm_top #(.NrHarts(NrHarts), .BusWidth(32), .DmBaseAddress(32'h1A110000), .SelectableHarts(12'hFF1)) i_dut (
    .clk_i(clk), .rst_ni(rst_n), .testmode_i(1'b0), .ndmreset_o(), .dmactive_o(), .debug_req_o(debug_req),
    .unavailable_i('0), .hartinfo_i('0),
    .slave_req_i(req), .slave_we_i(we), .slave_addr_i(addr), .slave_be_i(4'hf), .slave_wdata_i(wdata), .slave_rdata_o(rdata),
    .master_req_o(), .master_add_o(), .master_we_o(), .master_wdata_o(), .master_be_o(), .master_gnt_i(1'b0),
    .master_r_valid_i(1'b0), .master_r_err_i(1'b0), .master_r_other_err_i(1'b0), .master_r_rdata_i('0),
    .dmi_rst_ni(1'b1), .dmi_req_valid_i(dmi_valid), .dmi_req_ready_o(dmi_ready), .dmi_req_i(dmi_req),
    .dmi_resp_valid_o(rsp_valid), .dmi_resp_ready_i(1'b1), .dmi_resp_o(dmi_rsp));

  semaphore bus = new(1);
  task automatic mem(input bit w, input logic [31:0] a, d, output logic [31:0] r);
    bus.get(1);
    @(negedge clk); req = 1; we = w; addr = a; wdata = d;
    @(negedge clk); req = 0; we = 0; r = rdata;
    bus.put(1);
  endtask

  bit halted[NrHarts];
  int n_cmd[NrHarts], n_resume[NrHarts];
  for (genvar h = 0; h < NrHarts; h++) begin: gen_hart
    initial begin
      logic [31:0] r;
      wait (rst_n);
      forever begin
        while (!halted[h]) begin @(negedge clk); if (debug_req[h]) halted[h] = 1; end
        while (halted[h]) begin
          mem(1, 32'h100, h, r);
          mem(0, 32'h400 + (h & ~3), 0, r);
          r = r >> (8*(h & 3));
          if (r[0]) begin mem(1, 32'h108, 0, r); n_cmd[h]++; end
          else if (r[1]) begin mem(1, 32'h110, h, r); n_resume[h]++; halted[h] = 0; end
        end
      end
    end
  end

  task automatic dmi(input dm::dtm_op_e op, input logic [6:0] a, input logic [31:0] d, output logic [31:0] r);
    @(negedge clk); dmi_valid = 1; dmi_req = '{addr: a, op: op, data: d};
    while (!dmi_ready) @(negedge clk);
    @(negedge clk); dmi_valid = 0;
    while (!rsp_valid) @(negedge clk);
    r = dmi_rsp.data;
    repeat (4) @(negedge clk);
  endtask
  logic [31:0] r;
  int errs = 0;
  task automatic wr(logic [6:0] a, logic [31:0] d); dmi(dm::DTM_WRITE, a, d, r); endtask
  localparam bit [31:0] HALT = 32'h8000_0001, RESUME = 32'h4000_0001, ACKRST = 32'h1000_0001, ACT = 32'h1;
  function automatic logic [31:0] sel(int h); return h << 16; endfunction
  task automatic idle(); repeat (400) @(negedge clk); endtask
  task automatic check(string s, bit ok);
    $display("%s %s", ok ? "ok   " : "ERROR", s); if (!ok) errs++;
  endtask

  initial begin
    static int harts[4] = '{0, 5, 9, 11};
    repeat (5) @(negedge clk); rst_n = 1;
    wr(7'h10, ACT);

    // Acknowledge the reset of a hart in the write which selects it
    wr(7'h10, ACKRST | sel(5));
    dmi(dm::DTM_READ, 7'h11, 0, r);
    check("ackhavereset with a new hartsel reaches the new hart", r[19:18] == 2'b00);
    wr(7'h10, ACT | sel(0));
    dmi(dm::DTM_READ, 7'h11, 0, r);
    check("ackhavereset with a new hartsel leaves the old hart alone", r[19:18] == 2'b11);

    // Every hart twice: the second time its ack of the first resume is still set
    for (int round = 1; round <= 3; round++) begin
      foreach (harts[i]) begin wr(7'h10, HALT | sel(harts[i])); idle(); end
      foreach (harts[i]) begin
        wr(7'h10, ACT | sel(4));
        wr(7'h10, RESUME | sel(harts[i])); idle();
        dmi(dm::DTM_READ, 7'h11, 0, r);
        check($sformatf("round %0d: select and resume hart %0d in one write", round, harts[i]),
              n_resume[harts[i]] == round && r[17:16] == 2'b11 && r[11:10] == 2'b11);
      end
      // Bring back the harts which stayed halted, with the two writes of the workaround
      foreach (harts[i]) if (halted[harts[i]]) begin
        wr(7'h10, ACT | sel(harts[i])); wr(7'h10, RESUME | sel(harts[i])); idle(); n_resume[harts[i]] = round;
      end
    end

    // Commands after an error
    wr(7'h10, HALT | sel(5)); idle();
    n_cmd[5] = 0;
    wr(7'h17, 32'h00221008); idle();
    check("a command runs", n_cmd[5] == 1);
    wr(7'h17, 32'h0022C008); idle();
    dmi(dm::DTM_READ, 7'h16, 0, r);
    check("an unsupported command sets cmderr", r[10:8] == 3'd2 && n_cmd[5] == 1);
    wr(7'h17, 32'h00221008); idle();
    check("no command starts with cmderr set", n_cmd[5] == 1);
    wr(7'h18, 32'h1); wr(7'h04, 32'h0); idle();
    check("no autoexec starts with cmderr set", n_cmd[5] == 1);
    wr(7'h16, 32'h700);
    wr(7'h17, 32'h00221008); idle();
    dmi(dm::DTM_READ, 7'h16, 0, r);
    check("commands run again after the clear", n_cmd[5] == 2 && r[10:8] == 0);
    if (errs == 0) $display("PASS"); else $display("FAIL");
    $finish;
  end
  initial begin #5ms; $display("FAIL: timeout"); $finish; end
endmodule
