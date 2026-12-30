  // Cycle trace of the vector unit, +dbg=1
  `define SP i_dut.gen_spatz_cc_no_rvd.i_spatz_cc.i_spatz
  int dbg = 0;
  initial void'($value$plusargs("dbg=%d", dbg));
  always_ff @(posedge clk) if (dbg != 0 && rst_n) begin
    if (`SP.i_controller.spatz_req_valid) $display("%0d ISSUE op %s id %0d unit %s vd %0d vs1 %0d vs2 %0d vl %0d sew %0d", cycles, `SP.spatz_req.op.name(), `SP.spatz_req.id, `SP.spatz_req.ex_unit.name(), `SP.spatz_req.vd, `SP.spatz_req.vs1, `SP.spatz_req.vs2, `SP.spatz_req.vl, `SP.spatz_req.vtype.vsew);
    if (|{`SP.sb_we, `SP.sb_re} && (|`SP.vrf_re || |`SP.vrf_we || dbg > 1)) $display("%0d VRF re %b/%b rv %b we %b/%b wv %b wa %h wd %h be %h", cycles, `SP.sb_re, `SP.vrf_re, `SP.vrf_rvalid, `SP.sb_we, `SP.vrf_we, `SP.vrf_wvalid, `SP.vrf_waddr, `SP.vrf_wdata[0], `SP.vrf_wbe[0]);
    if (`SP.vrf_rvalid[2:0] != 0) $display("%0d   vfu rd %h %h %h | %h %h %h", cycles, `SP.vrf_raddr[2], `SP.vrf_raddr[1], `SP.vrf_raddr[0], `SP.vrf_rdata[2], `SP.vrf_rdata[1], `SP.vrf_rdata[0]);
    if (`SP.vfu_rsp_valid) $display("%0d VFU rsp id %0d wb %b res %h", cycles, `SP.vfu_rsp.id, `SP.vfu_rsp.wb, `SP.vfu_rsp.result);
    if (`SP.vlsu_rsp_valid) $display("%0d VLSU rsp id %0d", cycles, `SP.vlsu_rsp.id);
    if (`SP.vsldu_rsp_valid) $display("%0d VSLDU rsp id %0d", cycles, `SP.vsldu_rsp.id);
    if (dbg > 1) $display("%0d   vfu st %s red %s vl_q %0d rv %b rr %b ops %b%b%b stall %b req %b sb %b wrote %b oprdy_q %b", cycles, `SP.i_vfu.state_q.name(), `SP.i_vfu.reduction_state_q.name(), `SP.i_vfu.vl_q, `SP.i_vfu.result_valid, `SP.i_vfu.result_ready, `SP.i_vfu.op1_is_ready, `SP.i_vfu.op2_is_ready, `SP.i_vfu.op3_is_ready, `SP.i_vfu.stall, `SP.i_vfu.spatz_req_valid, `SP.i_controller.scoreboard_q, `SP.i_controller.wrote_result_q, `SP.i_vfu.reduction_operand_ready_q);
    if (dbg > 1) $display("%0d   vlsu st %s cq %b/%b fin %b pend %b v0 %b rob %b mp %b rob_e %b", cycles, `SP.i_vlsu.state_q.name(), `SP.i_vlsu.commit_insn_valid, `SP.i_vlsu.commit_insn_q.id, `SP.i_vlsu.mem_insn_finished_q, `SP.i_vlsu.mem_insn_pending_q, `SP.i_vlsu.v0_t_read_done, `SP.i_vlsu.rob_rvalid, `SP.i_vlsu.commit_operation_valid, `SP.i_vlsu.rob_empty);
    if (dbg > 1) $display("%0d   sld req %b vl0 %b run %b st %s first %s cnt %0d pre %b wrq %b/%b", cycles, `SP.i_vsldu.spatz_req_valid, `SP.i_vsldu.is_vl_zero, `SP.i_vsldu.running_q, "-", `SP.i_vsldu.vreg_operation_first_q.name(), `SP.i_vsldu.vreg_counter_q, `SP.i_vsldu.prefetch_q, `SP.i_vsldu.vrf_req_valid_d, `SP.i_vsldu.vrf_req_ready_d);
    if (dbg > 1) for (int p = 0; p < 4; p++) if (`SP.i_vlsu.spatz_mem_req_valid_o[p] && `SP.i_vlsu.spatz_mem_req_ready_i[p]) $display("%0d   MEM p%0d we %b a %h d %h s %b", cycles, p, `SP.i_vlsu.spatz_mem_req_o[p].write, `SP.i_vlsu.spatz_mem_req_o[p].addr, `SP.i_vlsu.spatz_mem_req_o[p].data, `SP.i_vlsu.spatz_mem_req_o[p].strb);
  end
