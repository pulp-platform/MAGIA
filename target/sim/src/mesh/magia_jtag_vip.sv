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
 * JTAG debugger of the testbenches: drives the chained TAPs of the tiles and checks their debug modules
 */

module magia_jtag_vip #(
  parameter int unsigned NumTaps   = 1,
  parameter time         TckPeriod = 10ns
)(
  output logic tck_o,
  output logic tms_o,
  output logic trst_no,
  output logic td_o,
  input  logic td_i
);

  localparam int unsigned IrLen    = 5;
  localparam int unsigned DmiLen   = 41;
  localparam int unsigned IrChain  = IrLen*NumTaps;
  localparam int unsigned DrChain  = DmiLen + NumTaps - 1;
  localparam int unsigned IdChain  = 32*NumTaps;
  localparam int unsigned MaxChain = (IdChain > DrChain) ? IdChain : DrChain;
  localparam int unsigned MaxPolls = 200;

  localparam bit [IrLen-1:0] IrDmi    = 5'h11;
  localparam bit [IrLen-1:0] IrBypass = 5'h1F;
  localparam bit [31:0]      Idcode   = 32'h0000_0001;

  localparam bit [15:0] RegDcsr = 16'h07B0;
  localparam bit [15:0] RegDpc  = 16'h07B1;
  localparam bit [15:0] RegS0   = 16'h1008;
  localparam bit [15:0] RegS1   = 16'h1009;

  localparam bit [2:0] CauseEbreak  = 3'd1;
  localparam bit [2:0] CauseHaltReq = 3'd3;
  localparam bit [2:0] CauseStep    = 3'd4;
  localparam bit [2:0] ErrException = 3'd3;

  localparam bit [31:0] InstrLw     = 32'h0004_2403;  // lw s0, 0(s0)
  localparam bit [31:0] InstrSw     = 32'h0094_2023;  // sw s1, 0(s0)
  localparam bit [31:0] InstrEbreak = 32'h0010_0073;
  localparam bit [31:0] InstrBad    = 32'h0000_0000;

  int unsigned target;  // Tile whose TAP is on DMI

  initial begin
    tck_o   = 1'b0;
    tms_o   = 1'b1;
    td_o    = 1'b0;
    trst_no = 1'b1;
    #(TckPeriod);
    trst_no = 1'b0;
    #(TckPeriod);
    trst_no = 1'b1;
  end

/*******************************************************/
/**                  TAP Beginning                    **/
/*******************************************************/

  // TDO changes on the falling edge and is sampled before the rising one
  task automatic tick(input bit tms, input bit tdi, output bit tdo);
    tck_o = 1'b0;
    tms_o = tms;
    td_o  = tdi;
    #(TckPeriod/2);
    tdo   = td_i;
    tck_o = 1'b1;
    #(TckPeriod/2);
  endtask: tick

  task automatic idle(input int unsigned cycles);
    bit unused;
    for (int unsigned i = 0; i < cycles; i++) tick(1'b0, 1'b0, unused);
  endtask: idle

  // Bit 0 is shifted first: it ends in the TAP next to TDO, the one of the last tile
  task automatic scan(input bit ir, input int unsigned len, input bit [MaxChain-1:0] in, output bit [MaxChain-1:0] out);
    bit unused;
    out = '0;
    tick(1'b1, 1'b0, unused);
    if (ir) tick(1'b1, 1'b0, unused);
    tick(1'b0, 1'b0, unused);
    tick(1'b0, 1'b0, unused);
    for (int unsigned i = 0; i < len; i++) tick(i == len - 1, in[i], out[i]);
    tick(1'b1, 1'b0, unused);
    tick(1'b0, 1'b0, unused);
  endtask: scan

  task automatic reset_taps;
    bit unused;
    for (int unsigned i = 0; i < 6; i++) tick(1'b1, 1'b0, unused);
    idle(2);
  endtask: reset_taps

  task automatic select_tile(input int unsigned tile);
    bit [MaxChain-1:0] in, out;
    in     = '0;
    target = tile;
    for (int unsigned t = 0; t < NumTaps; t++) in[(NumTaps-1-t)*IrLen +: IrLen] = (t == tile) ? IrDmi : IrBypass;
    scan(1'b1, IrChain, in, out);
  endtask: select_tile

/*******************************************************/
/**                     TAP End                       **/
/*******************************************************/
/**              Debug Module Beginning               **/
/*******************************************************/

  task automatic dmi(input bit [6:0] addr, input bit [31:0] data, input bit [1:0] op, output bit [31:0] rdata);
    bit [MaxChain-1:0] in, out;
    int unsigned       pos;
    pos               = NumTaps - 1 - target;
    in                = '0;
    in[pos +: DmiLen] = {addr, data, op};
    scan(1'b0, DrChain, in, out);
    if (out[pos +: 2] != 2'b00) $fatal(1, "[JTAG] DMI error %0d on tile %0d", out[pos +: 2], target);
    rdata = out[pos + 2 +: 32];
    idle(16);
  endtask: dmi

  task automatic dmi_write(input dm::dm_csr_e addr, input bit [31:0] data);
    bit [31:0] unused;
    dmi(addr, data, 2'd2, unused);
  endtask: dmi_write

  task automatic dmi_read(input dm::dm_csr_e addr, output bit [31:0] data);
    bit [31:0] unused;
    dmi(addr, '0, 2'd1, unused);
    dmi('0,   '0, 2'd0, data);
  endtask: dmi_read

  task automatic wait_status(input bit [31:0] mask, input string what);
    bit [31:0] status;
    int        polls = 0;
    do begin
      dmi_read(dm::DMStatus, status);
      if (polls++ > MaxPolls) $fatal(1, "[JTAG] Tile %0d: %s, dmstatus 0x%08x", target, what, status);
    end while ((status & mask) != mask);
  endtask: wait_status

  // Moves data0 to or from a register, then runs the program buffer if exec is set
  task automatic access_register(input bit [15:0] regno, input bit write, input bit exec);
    bit [31:0] status;
    int        polls = 0;
    dmi_write(dm::Command, {8'h00, 1'b0, 3'd2, 1'b0, exec, 1'b1, write, regno});
    do begin
      dmi_read(dm::AbstractCS, status);
      if (polls++ > MaxPolls) $fatal(1, "[JTAG] Tile %0d: command on register 0x%04x never ends", target, regno);
    end while (status[12]);
    if (status[10:8] != 0)
      $fatal(1, "[JTAG] Tile %0d: command on register 0x%04x, error %0d", target, regno, status[10:8]);
  endtask: access_register

  task automatic read_register(input bit [15:0] regno, output bit [31:0] data);
    access_register(regno, 1'b0, 1'b0);
    dmi_read(dm::Data0, data);
  endtask: read_register

  task automatic write_register(input bit [15:0] regno, input bit [31:0] data);
    dmi_write(dm::Data0, data);
    access_register(regno, 1'b1, 1'b0);
  endtask: write_register

  // Memory seen by the halted hart; s0 and s1 are lost
  task automatic read_memory(input bit [31:0] addr, output bit [31:0] data);
    dmi_write(dm::ProgBuf0, InstrLw);
    dmi_write(dm::dm_csr_e'(dm::ProgBuf0 + 1), InstrEbreak);
    dmi_write(dm::Data0, addr);
    access_register(RegS0, 1'b1, 1'b1);
    read_register(RegS0, data);
  endtask: read_memory

  task automatic write_memory(input bit [31:0] addr, input bit [31:0] data);
    write_register(RegS1, data);
    dmi_write(dm::ProgBuf0, InstrSw);
    dmi_write(dm::dm_csr_e'(dm::ProgBuf0 + 1), InstrEbreak);
    dmi_write(dm::Data0, addr);
    access_register(RegS0, 1'b1, 1'b1);
  endtask: write_memory

/*******************************************************/
/**                 Debug Module End                  **/
/*******************************************************/
/**                  Test Beginning                   **/
/*******************************************************/

  task automatic check_idcodes;
    bit [MaxChain-1:0] out;
    scan(1'b0, IdChain, '0, out);
    for (int unsigned t = 0; t < NumTaps; t++)
      if (out[32*t +: 32] != Idcode)
        $fatal(1, "[JTAG] IDCODE 0x%08x from the TAP of tile %0d", out[32*t +: 32], NumTaps-1-t);
  endtask: check_idcodes

  // An illegal instruction in the program buffer ends with an exception, and the next command works
  task automatic check_exception(input int unsigned tile);
    bit [31:0] status;
    int        polls = 0;
    dmi_write(dm::ProgBuf0, InstrBad);
    dmi_write(dm::Command, 32'h0024_0000);
    do dmi_read(dm::AbstractCS, status); while (status[12] && polls++ < MaxPolls);
    if (status[12] || status[10:8] != ErrException)
      $fatal(1, "[JTAG] Tile %0d: abstractcs 0x%08x after an illegal instruction", tile, status);
    dmi_write(dm::AbstractCS, 32'h0000_0700);
  endtask: check_exception

  // System bus access is not connected: it must answer with an error and not hang
  task automatic check_system_bus(input int unsigned tile);
    bit [31:0] status;
    dmi_write(dm::SBCS, 32'h0014_0000);
    dmi_write(dm::SBAddress0, 32'h8C00_0080);
    idle(50);
    dmi_read(dm::SBCS, status);
    if (status[21] || status[14:12] == 0) $fatal(1, "[JTAG] Tile %0d: sbcs 0x%08x, no error", tile, status);
    dmi_write(dm::SBCS, 32'h0000_7000);
  endtask: check_system_bus

  task automatic check_missing_hart(input int unsigned tile);
    bit [31:0] status;
    dmi_write(dm::DMControl, 32'h03FF_0001);
    dmi_read(dm::DMStatus, status);
    if (!status[15]) $fatal(1, "[JTAG] Tile %0d: dmstatus 0x%08x, hart 1023 exists", tile, status);
    // Harts 1 to 3 have no core
    for (int unsigned h = 1; h < 4; h++) begin
      dmi_write(dm::DMControl, (h << 16) | 32'h1);
      dmi_read(dm::DMStatus, status);
      if (!status[15] && (!status[13] || status[11:8] != 0))
        $fatal(1, "[JTAG] Tile %0d: dmstatus 0x%08x, hart %0d is available", tile, status, h);
    end
    dmi_write(dm::DMControl, 32'h0000_0001);
    dmi_read(dm::Hartinfo, status);
    if (status[16:0] != 0) $fatal(1, "[JTAG] Tile %0d: hartinfo 0x%08x", tile, status);
  endtask: check_missing_hart

  // A core that never started is not available, and a halt request withdrawn before its start leaves nothing
  task automatic check_off_hart(input int unsigned tile, input int unsigned hart);
    bit [31:0] status;
    reset_taps();
    select_tile(tile);
    dmi_write(dm::DMControl, 32'h0000_0001);
    dmi_write(dm::DMControl, 32'h8000_0001 | (hart << 16));
    idle(200);
    dmi_read(dm::DMStatus, status);
    if (!status[13] || status[11:8] != 0)
      $fatal(1, "[JTAG] Tile %0d: dmstatus 0x%08x, hart %0d is off", tile, status, hart);
    dmi_write(dm::DMControl, 32'h0000_0001 | (hart << 16));
    $display("[JTAG] Tile %0d hart %0d is off", tile, hart);
  endtask: check_off_hart

  task automatic resume_hart(input bit [31:0] dmcontrol);
    dmi_write(dm::DMControl, dmcontrol | 32'h4000_0000);
    wait_status(32'h0003_0000, "the hart does not resume");
    dmi_write(dm::DMControl, dmcontrol);
  endtask: resume_hart

  task automatic check_cause(input int unsigned tile, input int unsigned hart, input bit [2:0] cause);
    bit [31:0] dcsr;
    read_register(RegDcsr, dcsr);
    if (dcsr[8:6] != cause) $fatal(1, "[JTAG] Tile %0d hart %0d: dcsr 0x%08x, wrong cause", tile, hart, dcsr);
  endtask: check_cause

  // A hart asleep in cv.elw does not count: the counter and the single steps are skipped
  task automatic debug_hart(input int unsigned tile, input int unsigned hart, input bit [31:0] vars, input bit sleeps);
    bit [31:0] dmcontrol, dcsr, dpc, next_dpc, s0, s1, count_first, count_last;
    reset_taps();
    check_idcodes();
    select_tile(tile);

    dmi_write(dm::DMControl, 32'h0000_0001);
    check_missing_hart(tile);
    check_system_bus(tile);
    dmcontrol        = '0;
    dmcontrol[0]     = 1'b1;
    dmcontrol[25:16] = 10'(hart);
    dmi_write(dm::DMControl, dmcontrol | 32'h8000_0000);
    wait_status(32'h0000_0300, "the hart does not halt");
    dmi_write(dm::DMControl, dmcontrol);
    // cv32e40px reports a halt during cv.elw as an ebreak
    check_cause(tile, hart, sleeps ? CauseEbreak : CauseHaltReq);

    if (!sleeps) begin
      read_register(RegDcsr, dcsr);
      write_register(RegDcsr, dcsr | 32'h0000_0004);
      for (int unsigned i = 0; i < 4; i++) begin
        read_register(RegDpc, dpc);
        resume_hart(dmcontrol);
        wait_status(32'h0000_0300, "the hart does not halt after a step");
        check_cause(tile, hart, CauseStep);
        read_register(RegDpc, next_dpc);
        if (next_dpc == dpc) $fatal(1, "[JTAG] Tile %0d hart %0d: a step stays at 0x%08x", tile, hart, dpc);
      end
      write_register(RegDcsr, dcsr);
    end

    read_register(RegS0, s0);
    read_register(RegS1, s1);
    read_register(RegDpc, dpc);
    if (dpc[31:24] != 8'h8C) $fatal(1, "[JTAG] Tile %0d hart %0d: dpc 0x%08x is not in the code", tile, hart, dpc);
    check_exception(tile);
    read_memory(vars, count_first);
    idle(200);
    read_memory(vars, count_last);
    if (!sleeps && (count_first == 0 || count_first != count_last))
      $fatal(1, "[JTAG] Tile %0d hart %0d: counter from %0d to %0d while halted", tile, hart, count_first, count_last);
    write_memory(vars + 4, 32'hDEB0_6E00 | count_last[7:0]);
    write_register(RegS0, s0);
    write_register(RegS1, s1);

    resume_hart(dmcontrol);
    $display("[JTAG] Tile %0d hart %0d halted at 0x%08x, counter %0d, resumed", tile, hart, dpc, count_last);
  endtask: debug_hart

/*******************************************************/
/**                     Test End                      **/
/*******************************************************/

endmodule: magia_jtag_vip
