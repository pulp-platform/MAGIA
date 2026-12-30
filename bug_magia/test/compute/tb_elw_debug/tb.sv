// Copyright 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT.
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Author: Luca Balboni, Fondazione Chips-IT
//
// cv32e40px on a small memory, with an event register that grants cv.elw only when an event is pending.
// The debug handler is a program of the test, it saves dcsr and dpc.

module tb;
  timeunit 1ns; timeprecision 1ps;

  logic clk = 1'b0, rst_n = 1'b0;
  always #1 clk = ~clk;

  logic [31:0] mem[4096];
  logic i_req, i_rvalid_q, d_req, d_gnt, d_rvalid_q, d_we, dbg_req, is_event, sleep;
  logic [31:0] i_addr, i_rdata_q, d_addr, d_wdata, d_rdata_q;
  logic [3:0] d_be;
  logic event_q, event_set;
  int halt_at = -1, event_at = -1, cycles = 0, reads_q = 0;

  // As event_unit_core: a debug request grants the wait one cycle later without an event, the core replays it
  logic dbg_wait_q, dbg_core_q;
  assign is_event = d_req && !d_we && d_addr == 32'h0000_3F00;
  assign d_gnt    = d_req && (!is_event || (dbg_req ? dbg_wait_q : event_q));

  always_ff @(posedge clk) begin
    i_rvalid_q <= i_req && rst_n;
    i_rdata_q  <= mem[i_addr[13:2]];
    d_rvalid_q <= d_req && d_gnt && rst_n;
    d_rdata_q  <= is_event ? 32'h1 : mem[d_addr[13:2]];
    if (d_req && d_gnt && d_we) mem[d_addr[13:2]] <= d_wdata;
    if (!rst_n) begin
      event_q    <= 1'b0;
      dbg_req    <= 1'b0;
      dbg_wait_q <= 1'b0;
      dbg_core_q <= 1'b0;
    end else begin
      cycles <= cycles + 1;
      dbg_wait_q <= is_event && dbg_req && !d_gnt;
      dbg_core_q <= dbg_req;
      event_q    <= (event_q && !(is_event && d_gnt && !dbg_req)) || cycles == event_at;
      if (is_event && d_gnt && !dbg_req) reads_q <= reads_q + 1;
      if (cycles == halt_at) dbg_req <= 1'b1;
      if (halted) dbg_req <= 1'b0;
    end
  end

  logic halted;
  cv32e40px_core #(
    .COREV_PULP      ( 1 ),
    .COREV_CLUSTER   ( 1 ),
    .A_EXTENSION     ( 1 ),
    .NUM_MHPMCOUNTERS( 1 )
  ) i_dut (
    .clk_i               ( clk         ),
    .rst_ni              ( rst_n       ),
    .pulp_clock_en_i     ( 1'b1        ),
    .scan_cg_en_i        ( 1'b0        ),
    .boot_addr_i         ( 32'h0       ),
    .mtvec_addr_i        ( 32'h0       ),
    .dm_halt_addr_i      ( 32'h800     ),
    .hart_id_i           ( 32'h0       ),
    .dm_exception_addr_i ( 32'h800     ),
    .instr_req_o         ( i_req       ),
    .instr_gnt_i         ( i_req       ),
    .instr_rvalid_i      ( i_rvalid_q  ),
    .instr_addr_o        ( i_addr      ),
    .instr_rdata_i       ( i_rdata_q   ),
    .data_req_o          ( d_req       ),
    .data_gnt_i          ( d_gnt       ),
    .data_rvalid_i       ( d_rvalid_q  ),
    .data_we_o           ( d_we        ),
    .data_be_o           ( d_be        ),
    .data_addr_o         ( d_addr      ),
    .data_wdata_o        ( d_wdata     ),
    .data_atop_o         (             ),
    .data_rdata_i        ( d_rdata_q   ),
    .apu_gnt_i           ( 1'b0        ),
    .apu_rvalid_i        ( 1'b0        ),
    .apu_result_i        ( '0          ),
    .apu_flags_i         ( '0          ),
    .x_compressed_ready_i( 1'b0        ),
    .x_compressed_resp_i ( '0          ),
    .x_issue_ready_i     ( 1'b0        ),
    .x_issue_resp_i      ( '0          ),
    .x_mem_valid_i       ( 1'b0        ),
    .x_mem_req_i         ( '0          ),
    .x_result_valid_i    ( 1'b0        ),
    .x_result_i          ( '0          ),
    .irq_i               ( '0          ),
    .debug_req_i         ( dbg_core_q  ),
    .debug_halted_o      ( halted      ),
    .fetch_enable_i      ( 1'b1        ),
    .core_sleep_o        ( sleep       ),
    // Not used here
    .apu_busy_o(), .apu_req_o(), .apu_operands_o(), .apu_op_o(), .apu_flags_o(),
    .x_compressed_valid_o(), .x_compressed_req_o(), .x_issue_valid_o(), .x_issue_req_o(), .x_commit_valid_o(), .x_commit_o(),
    .x_mem_ready_o(), .x_mem_resp_o(), .x_mem_result_valid_o(), .x_mem_result_o(), .x_result_ready_o(),
    .irq_ack_o(), .irq_id_o(), .debug_havereset_o(), .debug_running_o()
  );

  string hex, vcd;
  initial begin
    if ($value$plusargs("vcd=%s", vcd)) begin
      $dumpfile(vcd);
      $dumpvars(0, tb);
    end
    void'($value$plusargs("hex=%s", hex));
    void'($value$plusargs("halt_at=%d", halt_at));
    void'($value$plusargs("event_at=%d", event_at));
    $readmemh(hex, mem);
    repeat (5) @(negedge clk);
    rst_n = 1'b1;
    repeat (3000) @(negedge clk) if (mem[12'hE00] != 0) break;
    // Log of the debug handler: entries, then {dcsr, dpc} of each one
    $display("done %0d entries %0d event reads %0d", mem[12'hE00], mem[12'hE01], reads_q);
    for (int i = 0; i < mem[12'hE01] && i < 12; i++) $display("cause %0d dpc %h", mem[12'hE02+2*i][8:6], mem[12'hE03+2*i]);
    $finish;
  end
endmodule
