// Copyright 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT.
// Solderpad Hardware License, Version 0.51, see LICENSE.SHL for details.
// SPDX-License-Identifier: SHL-0.51
//
// Author: Luca Balboni, Fondazione Chips-IT
//
// cv32e40px as MAGIA instantiates it (magia_cv32e40px_wrap), on OBI memories with random grant and
// response latency, random interrupts and halts. The memory is dumped at the end and compared with iss.py.

module tb;
  timeunit 1ns; timeprecision 1ps;

  localparam logic [31:0] Mmio = 32'h0002_0000;  // 0: irq clear mask, 4: debug clear, 8: end, 10: event for cv.elw

  logic clk = 1'b0, rst_n = 1'b1;
  always #1 clk = ~clk;

  logic [31:0] mem[32768];
  int gnt_pct = 100, lat = 1, irq_rate = 0, dbg_rate = 0, timeout = 200000, elw_lat = 0, halt_at = 0;
  bit trace = 1'b0, igate = 1'b0;

  logic i_req, i_gnt, i_rvalid, d_req, d_gnt, d_rvalid, d_we, dbg_req, sleep, halted, i_ok, d_ok;
  logic [31:0] i_addr, i_rdata, d_addr, d_wdata, d_rdata, irq;
  logic [3:0] d_be;
  logic [5:0] d_atop;
  int elw_cnt, cycles = 0;
  logic is_elw;

  typedef struct packed { logic [31:0] data; int t; } rsp_t;
  rsp_t iq[$], dq[$];
  logic        res_v = 1'b0;
  logic [31:0] res_a;

  assign is_elw = d_req && !d_we && d_addr[31:4] == 28'h0002_001;
  assign i_gnt  = i_req && i_ok;
  assign d_gnt  = d_req && d_ok && (!is_elw || elw_cnt == 0);

  function automatic int unsigned rnd(int n);
    return $urandom_range(n - 1);
  endfunction

  function automatic logic [31:0] amo(logic [4:0] f, logic [31:0] o, logic [31:0] b);
    case (f)
      5'd1:    return b;
      5'd0:    return o + b;
      5'd4:    return o ^ b;
      5'd12:   return o & b;
      5'd8:    return o | b;
      5'd16:   return $signed(o) < $signed(b) ? o : b;
      5'd20:   return $signed(o) > $signed(b) ? o : b;
      5'd24:   return o < b ? o : b;
      default: return o > b ? o : b;
    endcase
  endfunction

  always @(posedge clk) begin
    automatic logic [31:0] o, w;
    automatic rsp_t r;
    automatic bit fin = 1'b0;
    if (!rst_n) begin
      i_rvalid <= 1'b0; d_rvalid <= 1'b0; irq <= '0; dbg_req <= 1'b0; elw_cnt <= 0; i_ok <= 1'b0; d_ok <= 1'b0;
    end else begin
      cycles <= cycles + 1;
      i_ok <= rnd(100) < gnt_pct;
      d_ok <= rnd(100) < gnt_pct;
      if (!is_elw || d_gnt) elw_cnt <= elw_lat == 0 ? 0 : rnd(elw_lat);
      else if (elw_cnt != 0) elw_cnt <= elw_cnt - 1;
      // Fetch
      if (i_gnt) begin
        r.data = mem[i_addr[16:2]]; r.t = cycles + rnd(lat);
        iq.push_back(r);
      end
      i_rvalid <= 1'b0;
      if (iq.size() != 0 && iq[0].t <= cycles) begin
        r = iq.pop_front(); i_rvalid <= 1'b1; i_rdata <= r.data;
      end
      // Data
      if (d_gnt) begin
        o = d_addr[17] ? 32'h5A5A_0000 : mem[d_addr[16:2]];
        w = d_wdata;
        r.data = o;
        if (d_atop[5] && d_atop[4:0] == 5'd2) begin res_v = 1'b1; res_a = d_addr; end
        else if (d_atop[5] && d_atop[4:0] == 5'd3) begin r.data = (res_v && res_a == d_addr) ? 32'd0 : 32'd1; res_v = 1'b0; end
        else if (d_atop[5]) w = amo(d_atop[4:0], o, d_wdata);
        if (d_we) begin
          if (d_addr[17]) begin
            case (d_addr[3:2])
              2'd0:    irq <= irq & ~w;
              2'd1:    dbg_req <= 1'b0;
              default: fin = 1'b1;
            endcase
          end else if (r.data != 32'd1 || d_atop != 6'h23)
            for (int b = 0; b < 4; b++) if (d_be[b]) mem[d_addr[16:2]][8*b+:8] = w[8*b+:8];
          if (d_atop == 6'd0) r.data = 32'hDEAD_BEEF;
        end
        if (trace) $display("%0d %s %08x be %x %08x atop %02x", cycles, d_we ? "W" : "R", d_addr, d_be, d_we ? w : o, d_atop);
        r.t = cycles + rnd(lat);
        dq.push_back(r);
      end
      d_rvalid <= 1'b0;
      if (dq.size() != 0 && dq[0].t <= cycles) begin
        r = dq.pop_front(); d_rvalid <= 1'b1; d_rdata <= r.data;
      end
      if (irq_rate != 0 && rnd(irq_rate) == 0) irq[16 + rnd(16)] <= 1'b1;
      if (dbg_rate != 0 && rnd(dbg_rate) == 0 && !halted) dbg_req <= 1'b1;
      if (halt_at != 0 && cycles == halt_at) dbg_req <= 1'b1;
      if (halted) dbg_req <= 1'b0;
      if (fin || cycles > timeout) begin
        string dump;
        $display("%s cycles %0d", fin ? "DONE" : "TIMEOUT", cycles);
        if ($value$plusargs("dump=%s", dump)) $writememh(dump, mem);
        $finish;
      end
    end
  end

  magia_cv32e40px_wrap #(
    .COREV_PULP       ( 1  ),
    .COREV_CLUSTER    ( 1  ),
    .FPU              ( 1  ),
    .FPU_ADDMUL_LAT   ( 1  ),
    .FPU_OTHERS_LAT   ( 1  ),
    .ZFINX            ( 1  ),
    .A_EXTENSION      ( 1  ),
    .NUM_MHPMCOUNTERS ( 29 )
  ) i_dut (
    .clk_i               ( clk          ),
    .rst_ni              ( rst_n        ),
    .pulp_clock_en_i     ( 1'b1         ),
    .scan_cg_en_i        ( 1'b0         ),
    .boot_addr_i         ( 32'h1000     ),
    .mtvec_addr_i        ( 32'h0        ),
    .dm_halt_addr_i      ( 32'h700      ),
    .hart_id_i           ( 32'd5        ),
    .dm_exception_addr_i ( 32'h7F0      ),
    .instr_req_o         ( i_req        ),
    .instr_gnt_i         ( i_gnt        ),
    .instr_rvalid_i      ( i_rvalid     ),
    .instr_addr_o        ( i_addr       ),
    .instr_rdata_i       ( i_rdata      ),
    .data_req_o          ( d_req        ),
    .data_gnt_i          ( d_gnt        ),
    .data_rvalid_i       ( d_rvalid     ),
    .data_we_o           ( d_we         ),
    .data_be_o           ( d_be         ),
    .data_addr_o         ( d_addr       ),
    .data_wdata_o        ( d_wdata      ),
    .data_atop_o         ( d_atop       ),
    .data_rdata_i        ( d_rdata      ),
    .irq_i               ( irq          ),
    .irq_ack_o           (              ),
    .irq_id_o            (              ),
    .debug_req_i         ( dbg_req      ),
    .debug_havereset_o   (              ),
    .debug_running_o     (              ),
    .debug_halted_o      ( halted       ),
    .fetch_enable_i      ( 1'b1         ),
    .core_sleep_o        ( sleep        )
  );

  // Register writes, for the comparison with the trace of the model
  always_ff @(posedge clk) if (trace && rst_n) begin
    if (i_dut.i_cv32e40px_top.core_i.id_stage_i.id_valid_o && i_dut.i_cv32e40px_top.core_i.id_stage_i.is_decoding_o)
      $display("%0d ID %08x %08x", cycles, i_dut.i_cv32e40px_top.core_i.id_stage_i.pc_id_i, i_dut.i_cv32e40px_top.core_i.id_stage_i.instr);
    if (i_dut.i_cv32e40px_top.core_i.id_stage_i.register_file_i.we_a_i)
      $display("%0d x%0d=%08x lsu", cycles, i_dut.i_cv32e40px_top.core_i.id_stage_i.register_file_i.waddr_a_i, i_dut.i_cv32e40px_top.core_i.id_stage_i.register_file_i.wdata_a_i);
    if (i_dut.i_cv32e40px_top.core_i.id_stage_i.register_file_i.we_b_i)
      $display("%0d x%0d=%08x alu", cycles, i_dut.i_cv32e40px_top.core_i.id_stage_i.register_file_i.waddr_b_i, i_dut.i_cv32e40px_top.core_i.id_stage_i.register_file_i.wdata_b_i);
  end

  string hex, vcd;
  initial begin
    if ($value$plusargs("vcd=%s", vcd)) begin
      $dumpfile(vcd);
      $dumpvars(0, tb);
    end
    void'($value$plusargs("hex=%s", hex));
    void'($value$plusargs("gnt=%d", gnt_pct));
    void'($value$plusargs("lat=%d", lat));
    void'($value$plusargs("irq=%d", irq_rate));
    void'($value$plusargs("dbg=%d", dbg_rate));
    void'($value$plusargs("elw=%d", elw_lat));
    void'($value$plusargs("halt_at=%d", halt_at));
    void'($value$plusargs("timeout=%d", timeout));
    trace = $test$plusargs("trace") != 0;
    foreach (mem[i]) mem[i] = 32'h0;
    $readmemh(hex, mem);
    #1 rst_n = 1'b0; // the edge resets the flops behind the gated FPU clock
    repeat (5) @(negedge clk);
    rst_n = 1'b1;
  end
endmodule
