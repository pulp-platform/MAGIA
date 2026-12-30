// Copyright 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT.
// Solderpad Hardware License, Version 0.51, see LICENSE.SHL for details.
// SPDX-License-Identifier: SHL-0.51

// Spatz core complex as MAGIA instantiates it, on an ideal L1 with random grant stalls
module tb;
  timeunit 1ns; timeprecision 1ps;
  import magia_tile_pkg::*;

  localparam int unsigned NPorts   = 5;
  localparam logic [31:0] ConsAddr = 32'h0030_0000;  // Console
  localparam logic [31:0] ExitAddr = 32'h0030_0004;  // End of test, exit code

  logic clk = 1'b0;
  logic rst_n = 1'b1;
  always #5 clk = ~clk;

  core_hci_data_req_t [NPorts-1:0] hci_req;
  core_hci_data_rsp_t [NPorts-1:0] hci_rsp;
  core_obi_data_req_t obi_req;
  core_obi_data_rsp_t obi_rsp;
  logic        inst_req, inst_ready, flush;
  logic [31:0] inst_addr, inst_data;

  logic [31:0] l1  [2**18];
  logic [31:0] rom [2**16];
  int unsigned stall_pct = 0;
  int unsigned timeout   = 200000;
  int unsigned obi_lat   = 5;
  int unsigned l1_block  = 0;    // Cycles without L1 grants at the start of every 64
  int unsigned cycles;
  typedef struct packed { logic valid; logic [31:0] data; } obi_pipe_t;
  obi_pipe_t [31:0] obi_pipe = '0;
  logic [NPorts-1:0] gnt_en;
  logic obi_en, irq_meip = 1'b0;
  snitch_pkg::interrupts_t irq;
  int unsigned irq_at = 0;       // Cycle of the first interrupt request
  int unsigned irq_every = 0;    // Mean distance of random requests
  int unsigned irq_delay = 0;    // Cycles from a write of 2 to IrqAddr to the request
  int unsigned irq_cnt = 0;
  localparam logic [31:0] IrqAddr = 32'h0030_0008;  // 0 clears the request, 2 starts a delayed one
  always_comb begin
    irq      = '0;
    irq.meip = irq_meip;
  end

  spatz_cc_wrapper #(
    .BootAddr ( 32'h8C00_0000 )
  ) i_dut (
    .clk_i            ( clk          ),
    .rst_ni           ( rst_n        ),
    .test_mode_i      ( 1'b0         ),
    .hart_id_i        ( 32'd0        ),
    .tcdm_addr_base_i ( 32'h2000_0000),
    .irq_i            ( irq          ),
    .hci_master_req_o ( hci_req      ),
    .hci_master_rsp_i ( hci_rsp      ),
    .obi_master_req_o ( obi_req      ),
    .obi_master_rsp_i ( obi_rsp      ),
    .inst_req_o       ( inst_req     ),
    .inst_addr_o      ( inst_addr    ),
    .inst_cacheable_o (              ),
    .flush_i_valid_o  ( flush        ),
    .inst_data_i      ( inst_data    ),
    .inst_ready_i     ( inst_ready   ),
    .inst_error_i     ( 1'b0         ),
    .flush_i_ready_i  ( flush        ),
    .core_events_o    (              )
  );

  assign inst_ready = inst_req;
  assign inst_data  = rom[inst_addr[17:2]];

  always_comb begin
    for (int i = 0; i < NPorts; i++) hci_rsp[i].gnt = hci_req[i].req & gnt_en[i];
  end

  always_ff @(posedge clk) begin
    for (int i = 0; i < NPorts; i++) gnt_en[i] <= ($urandom_range(99) >= stall_pct) && (cycles % 64 >= l1_block);
    obi_en <= ($urandom_range(99) >= stall_pct);
    for (int i = 0; i < NPorts; i++) begin
      hci_rsp[i].r_valid <= rst_n & hci_req[i].req & hci_rsp[i].gnt;
      if (hci_req[i].req & hci_rsp[i].gnt) begin
        hci_rsp[i].r_data <= l1[hci_req[i].add[19:2]];
        if (!hci_req[i].wen)
          for (int b = 0; b < 4; b++)
            if (hci_req[i].be[b]) l1[hci_req[i].add[19:2]][8*b+:8] <= hci_req[i].data[8*b+:8];
      end
    end
    // The tile has two obi_cut and the slave in the way, at least 5 cycles
    for (int i = 1; i < 32; i++) obi_pipe[i] <= obi_pipe[i-1];
    obi_pipe[0].valid <= rst_n & obi_req.req & obi_rsp.gnt;
    if (rst_n & obi_req.req & obi_rsp.gnt) begin
      obi_pipe[0].data <= obi_req.a.addr[31:24] == 8'h8C ? rom[obi_req.a.addr[17:2]] : l1[obi_req.a.addr[19:2]];
      if (obi_req.a.we) begin
        if      (obi_req.a.addr == ConsAddr) $display("OUT %08x", obi_req.a.wdata);
        else if (obi_req.a.addr == ExitAddr) begin
          $display("EXIT %0d cycles %0d", obi_req.a.wdata, cycles);
          $finish;
        end else if (obi_req.a.addr == IrqAddr) begin
          if (obi_req.a.wdata == 32'd2) irq_cnt <= irq_delay + 1;
          else irq_meip <= 1'b0;
        end else
          for (int b = 0; b < 4; b++)
            if (obi_req.a.be[b]) l1[obi_req.a.addr[19:2]][8*b+:8] <= obi_req.a.wdata[8*b+:8];
      end
    end
    cycles <= rst_n ? cycles + 1 : 0;
    if (irq_at != 0 && cycles == irq_at) irq_meip <= 1'b1;
    if (irq_every != 0 && $urandom_range(irq_every) == 0) irq_meip <= 1'b1;
    if (irq_cnt != 0) irq_cnt <= irq_cnt - 1;
    if (irq_cnt == 1) irq_meip <= 1'b1;
    if (cycles > timeout) begin
      $display("TIMEOUT pc %08x", inst_addr);
      $finish;
    end
  end
  assign obi_rsp.gnt = obi_req.req & obi_en;
  always_comb begin
    obi_rsp.rvalid  = obi_pipe[obi_lat-1].valid;
    obi_rsp.r       = '0;
    obi_rsp.r.rdata = obi_pipe[obi_lat-1].data;
  end

  logic trace = 1'b0;
  always_ff @(posedge clk) if (trace) begin
    for (int i = 0; i < NPorts; i++) begin
      if (hci_req[i].req & hci_rsp[i].gnt) $display("%0d H%0d %s %08x be %x d %08x", cycles, i, hci_req[i].wen ? "R" : "W", hci_req[i].add, hci_req[i].be, hci_req[i].data);
      if (hci_rsp[i].r_valid) $display("%0d H%0d rsp %08x", cycles, i, hci_rsp[i].r_data);
    end
    if (obi_req.req & obi_rsp.gnt) $display("%0d OBI we %b %08x be %x d %08x", cycles, obi_req.a.we, obi_req.a.addr, obi_req.a.be, obi_req.a.wdata);
    if (obi_rsp.rvalid) $display("%0d OBI rsp %08x", cycles, obi_rsp.r.rdata);
    if (inst_req) $display("%0d PC %08x", cycles, inst_addr);
  end

  // Programs shared with Spike end with a store to tohost, the first word of L1
  string l1hex, dump;
  int unsigned done_cnt = 0;
  always_ff @(posedge clk) begin
    if (l1[0] == 32'd1) done_cnt <= done_cnt + 1;
    if (done_cnt == 300) begin
      if ($value$plusargs("dump=%s", dump)) $writememh(dump, l1, 32'h400, 32'hFFF);
      $display("DONE cycles %0d", cycles);
      $finish;
    end
  end

  string hex, vcd;
  initial begin
    if ($value$plusargs("vcd=%s", vcd)) begin
      $dumpfile(vcd);
      $dumpvars(0, tb);
    end
    foreach (l1[i])  l1[i]  = 32'h0;
    foreach (rom[i]) rom[i] = 32'h0000_0013;
    void'($value$plusargs("stall=%d", stall_pct));
    if ($test$plusargs("trace")) trace = 1'b1;
    void'($value$plusargs("obi_lat=%d", obi_lat));
    void'($value$plusargs("l1_block=%d", l1_block));
    void'($value$plusargs("timeout=%d", timeout));
    void'($value$plusargs("irq_at=%d", irq_at));
    void'($value$plusargs("irq_every=%d", irq_every));
    void'($value$plusargs("irq_delay=%d", irq_delay));
    if ($value$plusargs("hex=%s", hex)) $readmemh(hex, rom);
    if ($value$plusargs("l1hex=%s", l1hex)) $readmemh(l1hex, l1);
    #1 rst_n = 1'b0;
    repeat (10) @(posedge clk);
    #1 rst_n = 1'b1;
  end
endmodule
