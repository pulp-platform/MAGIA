// Copyright 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT.
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Author: Luca Balboni, Fondazione Chips-IT
//
// RedMulE as magia_isle instantiates it (obi2hwpe_ctrl and magia_redmule_wrap) on a 1 MiB memory with a latency of one
// cycle and random grants. A command file drives the registers, model.py writes it and checks the dumps.

module tb;
  timeunit 1ns; timeprecision 1ps;
  import magia_tile_pkg::*;

  localparam int unsigned MemWords = 1 << 18;
  localparam int unsigned NumBanks = 9;

  logic clk = 1'b0, rst_n = 1'b1;
  always #5 clk = ~clk;

  core_obi_data_req_t obi_req;
  core_obi_data_rsp_t obi_rsp;
  redmule_ctrl_req_t  ctrl_req;
  redmule_ctrl_rsp_t  ctrl_rsp;
  redmule_data_req_t  req;
  redmule_data_rsp_t  rsp;
  logic               busy, evt;

  obi2hwpe_ctrl i_obi2hwpe_ctrl (
    .obi_req_i  ( obi_req  ),
    .obi_rsp_o  ( obi_rsp  ),
    .ctrl_req_o ( ctrl_req ),
    .ctrl_rsp_i ( ctrl_rsp )
  );

  magia_redmule_wrap #(
    .CtrlIntfConfig ( redmule_pkg::HWPE_TARGET )
  ) i_dut (
    .clk_i              ( clk      ),
    .rst_ni             ( rst_n    ),
    .test_mode_i        ( 1'b0     ),
    .busy_o             ( busy     ),
    .evt_o              ( evt      ),
    .x_issue_req_i      ( 1'b0     ),
    .x_issue_resp_o     (          ),
    .x_issue_valid_i    ( 1'b0     ),
    .x_issue_ready_o    (          ),
    .x_register_i       ( 1'b0     ),
    .x_register_valid_i ( 1'b0     ),
    .x_register_ready_o (          ),
    .x_commit_i         ( 1'b0     ),
    .x_commit_valid_i   ( 1'b0     ),
    .x_result_o         (          ),
    .x_result_valid_o   (          ),
    .x_result_ready_i   ( 1'b0     ),
    .data_req_o         ( req      ),
    .data_rsp_i         ( rsp      ),
    .ctrl_req_i         ( ctrl_req ),
    .ctrl_rsp_o         ( ctrl_rsp )
  );

  /*******************************************************/
  /**                  Memory Beginning                 **/
  /*******************************************************/

  logic [31:0] mem[MemWords];
  logic        allow = 1'b1;
  int          gap_pct = 0, gap_len = 1, gap_left = 0, hold = 0;
  int          cycles = 0, stores = 0, loads = 0, evt_cnt = 0, evt_cycle = 0;
  logic [17:0] word;

  assign word = req.add[19:2];

  always_comb begin
    rsp.gnt  = allow;
    rsp.egnt = '1;
  end

  always_ff @(posedge clk) begin
    cycles <= cycles + 1;
    if (hold > 0) begin
      allow <= 1'b0;
      hold  = hold - 1;
    end else if (gap_left > 0) gap_left <= gap_left - 1;
    else if (allow && $urandom_range(99) < gap_pct) begin
      allow    <= 1'b0;
      gap_left <= $urandom_range(gap_len - 1);
    end else allow <= 1'b1;
    if (gap_pct == 0 && hold == 0 && gap_left == 0) allow <= 1'b1;
    rsp.r_valid  <= req.req && allow && rst_n;
    rsp.r_evalid <= '0;
    rsp.r_opc    <= '0;
    rsp.r_ecc    <= '0;
    rsp.r_user   <= '0;
    rsp.r_id     <= req.id;
    // Without a read the bus holds noise, as after a bank conflict
    for (int b = 0; b < NumBanks; b++) rsp.r_data[32*b +: 32] <= $urandom;
    if (req.req && allow) begin
      if (req.wen) begin
        loads <= loads + 1;
        for (int b = 0; b < NumBanks; b++) rsp.r_data[32*b +: 32] <= mem[word + 18'(b)];
      end else begin
        stores <= stores + 1;
        for (int b = 0; b < 4*NumBanks; b++)
          if (req.be[b]) mem[word + 18'(b/4)][8*(b%4) +: 8] <= req.data[8*b +: 8];
      end
    end
    if (evt) begin
      evt_cnt   <= evt_cnt + 1;
      evt_cycle <= cycles;
    end
  end

  /*******************************************************/
  /**                     Memory End                    **/
  /*******************************************************/
  /**                 Commands Beginning                **/
  /*******************************************************/

  // Requests change 1 ns after the edge, back-to-back accesses leave no idle cycle
  task automatic access(input logic we, input logic [31:0] add, input logic [31:0] data, output logic [31:0] rdata);
    automatic logic gnt;
    automatic core_obi_data_req_t next = '0;
    next.req     = 1'b1;
    next.a.addr  = add;
    next.a.we    = we;
    next.a.be    = '1;
    next.a.wdata = data;
    if ($time % 10 != 6) #1;
    obi_req = next;
    do begin
      #4 gnt = obi_rsp.gnt;
      @(posedge clk);
      #1;
    end while (!gnt);
    obi_req = '0;
    if (!we) begin
      while (!obi_rsp.rvalid) @(posedge clk) #1;
      rdata = obi_rsp.r.rdata;
    end
  endtask

  initial begin
    automatic int    fd, n, seen = 0;
    static int       from, to;
    automatic string name, cmd, file;
    automatic logic [31:0] a, b, r;
    obi_req = '0;
    if (!$value$plusargs("cmd=%s", name)) $fatal(1, "no +cmd");
    if ($value$plusargs("vcd=%s", file)) begin
      // With +from and +to only a window of a long run, in cycles
      if (!$value$plusargs("from=%d", from)) from = 0;
      if (!$value$plusargs("to=%d", to)) to = -1;
      fork
        begin
          wait (cycles >= from);
          $dumpfile(file);
          $dumpvars(0, tb);
          wait (cycles == to);
          $dumpoff;
        end
      join_none
    end
    fd = $fopen(name, "r");
    // Registers on a gated clock need the falling edge of the reset
    #2 rst_n = 1'b0;
    repeat (5) @(posedge clk);
    rst_n <= 1'b1;
    repeat (5) @(posedge clk);
    while ($fscanf(fd, "%s", cmd) == 1) begin
      case (cmd)
        "W": begin n = $fscanf(fd, "%h %h", a, b); access(1'b1, a, b, r); end
        "R": begin n = $fscanf(fd, "%h", a); access(1'b0, a, '0, r); $display("R %h %h @%0d", a, r, cycles); end
        "I": begin n = $fscanf(fd, "%s", file); $readmemh(file, mem); end
        "D": begin n = $fscanf(fd, "%s %h %h", file, a, b); $writememh(file, mem, a, b); end
        "N": begin n = $fscanf(fd, "%d", a); repeat (a) @(posedge clk); end
        "G": begin n = $fscanf(fd, "%d %d", gap_pct, gap_len); end
        // One stall: no grant for a cycles
        "S": begin n = $fscanf(fd, "%d", hold); end
        "Z": begin
          stores <= 0; loads <= 0;
          @(posedge clk);
        end
        // Wait for one more event, at most a cycles
        "E": begin
          n = $fscanf(fd, "%d", a);
          while (evt_cnt <= seen && a != 0) begin @(posedge clk); a--; end
          if (evt_cnt <= seen)
            $display("E timeout @%0d ctrl %0d config %0d sched %0d x_done %b w_done %b x_full %b w_valid %b shift %0d+%0d refill %b", cycles,
                     i_dut.i_redmule_top.i_control.current, i_dut.i_redmule_top.i_config_fifo.status_cnt_q,
                     i_dut.i_redmule_top.i_scheduler.current_state, i_dut.i_redmule_top.i_scheduler.x_done,
                     i_dut.i_redmule_top.i_scheduler.w_done, i_dut.i_redmule_top.x_buffer_flgs.full, i_dut.i_redmule_top.i_scheduler.w_valid_i,
                     i_dut.i_redmule_top.i_scheduler.x_shift_cnt_q, i_dut.i_redmule_top.i_scheduler.x_shift_offs_q, i_dut.i_redmule_top.i_scheduler.x_refill);
          else $display("E event @%0d stores %0d", evt_cycle, stores);
          seen = evt_cnt > seen ? seen + 1 : seen;
        end
        "F": seen = evt_cnt;
        // Wait until the engine is idle, at most a cycles
        "Q": begin
          n = $fscanf(fd, "%d", a);
          while (busy && a != 0) begin @(posedge clk); a--; end
          $display("Q %s @%0d stores %0d loads %0d events %0d", busy ? "busy" : "idle", cycles, stores, loads, evt_cnt);
        end
        // Read a register until it has value b
        "P": begin
          n = $fscanf(fd, "%h %h", a, b);
          n = 0;
          do begin access(1'b0, a, '0, r); n++; end while (r != b && n < 20000);
          $display("P %s @%0d polls %0d", r == b ? "ok" : "timeout", cycles, n);
        end
        // Read ACQUIRE until it gives a job id
        "A": begin
          n = 0;
          do begin access(1'b0, 32'h4, '0, r); n++; end while (r[31] && n < 100000);
          $display("A %h @%0d polls %0d", r, cycles, n);
        end
        "H": begin n = $fscanf(fd, "%s", file); $display("H %s", file); end
        default: $fatal(1, "command %s", cmd);
      endcase
    end
    repeat (5) @(posedge clk);
    $finish;
  end

  /*******************************************************/
  /**                    Commands End                   **/
  /*******************************************************/

endmodule
