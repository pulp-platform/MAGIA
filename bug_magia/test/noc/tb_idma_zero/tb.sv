/*
 * Copyright (C) 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT
 *
 * Licensed under the Solderpad Hardware License, Version 0.51
 * (the "License"); you may not use this file except in compliance
 * with the License. You may obtain a copy of the License at
 *
 *     http://solderpad.org/licenses/SHL-0.51
 *
 * Unless required by applicable law or agreed to in writing, software, hardware
 * and materials distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 * SPDX-License-Identifier: SHL-0.51
 *
 * Author: Luca Balboni, Fondazione Chips-IT
 *
 * Random 1D/2D transfers through idma_ctrl_mm, zero lengths included: done_id must not pass a transfer in flight
 */

module tb;
  import magia_pkg::*;
  import magia_tile_pkg::*;

  localparam int unsigned NumTransfers = 400;
  localparam int unsigned SlotBytes = 32'h4000;
  localparam int unsigned NumSlots = 4;

  logic clk, rst_n;
  core_obi_data_req_t cfg_req;
  core_obi_data_rsp_t cfg_rsp;
  idma_axi_req_t ar_req, aw_req;
  idma_axi_rsp_t ar_rsp, aw_rsp;
  idma_obi_req_t l1r_req, l1w_req;
  idma_obi_rsp_t l1r_rsp, l1w_rsp;
  logic a2o_done, o2a_done;

  idma_ctrl_mm i_dut (
    .clk_i           ( clk      ),
    .rst_ni          ( rst_n    ),
    .test_en_i       ( 1'b0     ),
    .clear_i         ( 1'b0     ),
    .obi_req_i       ( cfg_req  ),
    .obi_rsp_o       ( cfg_rsp  ),
    .axi_read_req_o  ( ar_req   ),
    .axi_read_rsp_i  ( ar_rsp   ),
    .axi_write_req_o ( aw_req   ),
    .axi_write_rsp_i ( aw_rsp   ),
    .obi_read_req_o  ( l1r_req  ),
    .obi_read_rsp_i  ( l1r_rsp  ),
    .obi_write_req_o ( l1w_req  ),
    .obi_write_rsp_i ( l1w_rsp  ),
    .irq_a2o_busy_o  (          ),
    .irq_a2o_start_o (          ),
    .irq_a2o_done_o  ( a2o_done ),
    .irq_a2o_error_o (          ),
    .irq_o2a_busy_o  (          ),
    .irq_o2a_start_o (          ),
    .irq_o2a_done_o  ( o2a_done ),
    .irq_o2a_error_o (          )
  );

  initial begin
    clk = 1'b0;
    forever #5ns clk = ~clk;
  end

  // Source and destination bytes, index 0 for L2 to L1 and 1 for L1 to L2
  logic [7:0] src [65536];
  logic [7:0] dst [2][65536];
  int unsigned errors;

  function automatic logic [255:0] rd_line(logic [31:0] a);
    for (int b = 0; b < 32; b++) rd_line[8*b +: 8] = src[{a[15:5], 5'(b)}];
  endfunction

  // L1: random grant, one cycle of latency, response never held
  logic l1r_gnt, l1w_gnt;
  always @(negedge clk) begin
    l1r_gnt = ($urandom_range(0, 3) != 0);
    l1w_gnt = ($urandom_range(0, 3) != 0);
  end
  always_comb begin
    l1r_rsp.gnt = l1r_gnt & l1r_req.req;
    l1w_rsp.gnt = l1w_gnt & l1w_req.req;
  end
  always @(posedge clk) begin
    l1r_rsp.rvalid <= rst_n & l1r_req.req & l1r_rsp.gnt;
    l1w_rsp.rvalid <= rst_n & l1w_req.req & l1w_rsp.gnt;
    l1r_rsp.r <= '0;
    l1w_rsp.r <= '0;
    l1r_rsp.r.rdata <= rd_line(l1r_req.a.addr);
    if (rst_n && l1w_req.req && l1w_rsp.gnt) begin
      for (int b = 0; b < 32; b++) if (l1w_req.a.be[b]) dst[0][{l1w_req.a.addr[15:5], 5'(b)}] <= l1w_req.a.wdata[8*b +: 8];
    end
  end

  function automatic void check_4k(logic [31:0] addr, logic [7:0] len);
    if ((addr[11:5] + 32'(len)) > 32'd127) begin
      errors++;
      $display("burst at %0h len %0d crosses 4 KiB", addr, len);
    end
  endfunction

  // L2 read
  initial begin
    automatic logic [31:0] a;
    automatic logic [7:0] n;
    ar_rsp = '0;
    forever begin
      @(negedge clk);
      ar_rsp.ar_ready = 1'b1;
      while (!(rst_n && ar_req.ar_valid)) @(negedge clk);
      a = ar_req.ar.addr;
      n = ar_req.ar.len;
      check_4k(a, n);
      @(negedge clk);
      ar_rsp.ar_ready = 1'b0;
      repeat ($urandom_range(0, 30)) @(negedge clk);
      for (int k = 0; k <= n; k++) begin
        ar_rsp.r_valid = 1'b1;
        ar_rsp.r.data = rd_line(a + 32 * k);
        ar_rsp.r.last = (k == n);
        do @(posedge clk); while (!ar_req.r_ready);
        @(negedge clk);
        ar_rsp.r_valid = 1'b0;
      end
    end
  end

  // L2 write
  initial begin
    automatic logic [31:0] a;
    automatic logic [7:0] n;
    aw_rsp = '0;
    forever begin
      @(negedge clk);
      aw_rsp.aw_ready = 1'b1;
      while (!(rst_n && aw_req.aw_valid)) @(negedge clk);
      a = aw_req.aw.addr;
      n = aw_req.aw.len;
      check_4k(a, n);
      @(negedge clk);
      aw_rsp.aw_ready = 1'b0;
      for (int k = 0; k <= n; k++) begin
        aw_rsp.w_ready = 1'b1;
        while (!aw_req.w_valid) @(negedge clk);
        for (int b = 0; b < 32; b++) if (aw_req.w.strb[b]) dst[1][16'(a + 32 * k + b)] = aw_req.w.data[8*b +: 8];
        if (aw_req.w.last != (k == n)) begin errors++; $display("wrong W last"); end
        @(negedge clk);
        aw_rsp.w_ready = 1'b0;
      end
      repeat ($urandom_range(0, 30)) @(negedge clk);
      aw_rsp.b_valid = 1'b1;
      do @(posedge clk); while (!aw_req.b_ready);
      @(negedge clk);
      aw_rsp.b_valid = 1'b0;
    end
  end

  task automatic reg_access(logic we, logic [31:0] addr, logic [31:0] data, output logic [31:0] rdata);
    @(negedge clk);
    cfg_req = '0;
    cfg_req.req = 1'b1;
    cfg_req.a.addr = addr;
    cfg_req.a.we = we;
    cfg_req.a.be = 4'hf;
    cfg_req.a.wdata = data;
    do @(posedge clk); while (!cfg_rsp.gnt);
    @(negedge clk);
    cfg_req.req = 1'b0;
    while (!cfg_rsp.rvalid) @(negedge clk);
    rdata = cfg_rsp.r.rdata;
  endtask

  typedef struct {
    logic [31:0] id;
    int unsigned slot, soff, doff, len, reps, sstride, dstride;
  } job_t;

  logic [7:0] exp_mem [2][65536];
  logic with_zero;

  function automatic void expect_job(int d, job_t j);
    for (int unsigned r = 0; r < j.reps; r++)
      for (int unsigned b = 0; b < j.len; b++)
        exp_mem[d][16'(j.slot * SlotBytes + j.doff + r * j.dstride + b)] = src[16'(j.soff + r * j.sstride + b)];
  endfunction

  function automatic void check_job(int d, job_t j);
    automatic int unsigned bad = 0;
    for (int unsigned b = 0; b < SlotBytes; b++)
      if (dst[d][j.slot * SlotBytes + b] != exp_mem[d][j.slot * SlotBytes + b]) bad++;
    if (bad != 0) begin
      errors++;
      if (errors < 6) $display("dir %0d: transfer %0d (len %0d) reported done with %0d wrong bytes", d, j.id, j.len, bad);
    end
  endfunction

  job_t jobs [$];

  task automatic poll(int d, logic [31:0] base, logic [31:0] next_id);
    automatic logic [31:0] done;
    reg_access(1'b0, base + 32'h84, '0, done);
    if (done >= next_id) begin
      errors++;
      if (errors < 6) $display("dir %0d: done_id %0d, last issued %0d", d, done, next_id - 1);
    end
    while (jobs.size() > 0 && done >= jobs[0].id) begin
      check_job(d, jobs[0]);
      void'(jobs.pop_front());
    end
  endtask

  task automatic run_dir(int d);
    automatic logic [31:0] base = IDMA_CTRL_ADDR_START + (d ? 32'h200 : 32'h0);
    automatic logic [31:0] x, next_id;
    automatic int unsigned wait_cnt;
    next_id = 32'd2;
    for (int unsigned t = 0; t < NumTransfers; t++) begin
      automatic job_t j;
      while (jobs.size() == NumSlots) poll(d, base, next_id);
      j.slot = t % NumSlots;
      j.reps = $urandom_range(1, 4);
      j.len = ($urandom_range(0, 3) == 0) ? $urandom_range(1000, 3000) : $urandom_range(1, 100);
      if (with_zero && $urandom_range(0, 4) == 0) j.len = 0;
      j.soff = $urandom_range(0, 32000);
      j.doff = $urandom_range(0, 500);
      j.sstride = j.len + $urandom_range(0, 200);
      j.dstride = j.len + $urandom_range(0, 200);
      expect_job(d, j);
      reg_access(1'b1, base + 32'h00, 32'hC00 | (d ? 32'h1000 : 32'h8000), x);
      reg_access(1'b1, base + 32'hd0, j.slot * SlotBytes + j.doff, x);
      reg_access(1'b1, base + 32'hd8, j.soff, x);
      reg_access(1'b1, base + 32'he0, j.len, x);
      reg_access(1'b1, base + 32'he8, j.dstride, x);
      reg_access(1'b1, base + 32'hf0, j.sstride, x);
      reg_access(1'b1, base + 32'hf8, j.reps, x);
      reg_access(1'b1, base + 32'h100, '0, x);
      reg_access(1'b1, base + 32'h108, '0, x);
      reg_access(1'b1, base + 32'h110, 32'd1, x);
      reg_access(1'b0, base + 32'h44, '0, j.id);
      if (j.id != next_id) begin errors++; $display("id %0d expected %0d", j.id, next_id); end
      next_id++;
      jobs.push_back(j);
      if ($urandom_range(0, 1)) poll(d, base, next_id);
    end
    wait_cnt = 0;
    while (jobs.size() > 0 && wait_cnt < 2000) begin
      poll(d, base, next_id);
      wait_cnt++;
    end
    if (jobs.size() > 0) begin
      errors++;
      $display("dir %0d: %0d transfers never reported done", d, jobs.size());
      jobs.delete();
    end
  endtask

  initial begin
    with_zero = !$test$plusargs("nozero");
    errors = 0;
    cfg_req = '0;
    for (int i = 0; i < 65536; i++) begin
      src[i] = 8'($urandom);
      for (int d = 0; d < 2; d++) begin
        dst[d][i] = 8'h00;
        exp_mem[d][i] = 8'h00;
      end
    end
    rst_n = 1'b0;
    repeat (5) @(negedge clk);
    rst_n = 1'b1;
    run_dir(0);
    run_dir(1);
    $display("%s zero lengths=%0b errors=%0d", errors == 0 ? "PASS" : "FAIL", with_zero, errors);
    $finish;
  end

  initial begin
    #50ms;
    $display("FAIL timeout errors=%0d", errors);
    $finish;
  end
endmodule
