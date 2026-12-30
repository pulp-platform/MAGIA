// A buffer_clear on the periph port at every distance from the _wait_clear read of the core
module tb;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  XBAR_PERIPH_BUS periph(); XBAR_PERIPH_BUS direct();
  logic [31:0] ev = '0; logic clk_en;
  event_unit_core #(.NB_CORES(8), .NB_BARR(4), .NB_HW_MUT(1)) i_dut (
    .clk_i(clk), .rst_ni(rst_n), .test_mode_i(1'b0), .master_event_lines_i(ev), .core_sw_events_o(), .core_sw_events_mask_o(),
    .hw_barr_id_o(), .mutex_rd_req_o(), .mutex_wr_req_o(), .mutex_msg_wdata_o(), .mutex_msg_rdata_i('0),
    .dispatch_pop_req_o(), .dispatch_pop_ack_o(), .dispatch_value_i('0), .dispatch_w_req_o(), .dispatch_w_data_o(), .dispatch_reg_sel_o(),
    .core_irq_req_o(), .core_irq_id_o(), .core_irq_ack_i(1'b0), .core_irq_ack_id_i('0), .core_busy_i(1'b0), .core_clock_en_o(clk_en),
    .dbg_req_i(1'b0), .core_dbg_req_o(), .periph_int_bus_slave(periph), .eu_direct_link_slave(direct));
  int errs = 0; logic [31:0] r;
  task automatic acc(virtual XBAR_PERIPH_BUS b, input bit rd, input logic [31:0] a, d);
    b.req = 1; b.wen = rd; b.add = a; b.wdata = d; #1;
    while (!b.gnt) begin @(negedge clk); #1; end
    @(negedge clk); b.req = 0; #1; r = b.r_rdata;
  endtask
  initial begin
    virtual XBAR_PERIPH_BUS p, d;
    p = periph; d = direct;
    p.req = 0; d.req = 0; p.id = 0; d.id = 0; p.be = '1; d.be = '1; p.wen = 1; d.wen = 1; p.add = 0; d.add = 0; p.wdata = 0; d.wdata = 0;
    repeat (3) @(negedge clk); rst_n = 1; @(negedge clk);
    acc(d, 0, 32'h0, 32'h1);                        // mask: event 0 only
    for (int t = 0; t < 6; t++) begin
      @(negedge clk); ev = 32'h101; @(negedge clk); ev = '0;  // event 0 wakes, event 8 is not in the mask
      fork
        begin repeat (2) @(negedge clk); acc(d, 1, 32'h3C, 0); if (r[0] !== 1'b1) begin errs++; $display("ERROR wait_clear reads %h", r); end end
        begin
          virtual XBAR_PERIPH_BUS q; q = periph;
          repeat (t) @(negedge clk);
          q.req = 1; q.wen = 0; q.add = 32'h28; q.wdata = 32'h100; #1; while (!q.gnt) begin @(negedge clk); #1; end
          @(negedge clk); q.req = 0;
        end
      join
      repeat (3) @(negedge clk);
      acc(d, 1, 32'h1C, 0);
      if (r !== 0) begin errs++; $display("ERROR clear %0d cycles after the event: buffer %h, expected 0", t, r); end
      acc(d, 0, 32'h28, '1);
    end
    if (errs == 0) $display("PASS"); else $display("FAIL");
    $finish;
  end
endmodule
