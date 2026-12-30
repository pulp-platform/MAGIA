# Copyright 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT.
# Solderpad Hardware License, Version 0.51, see LICENSE.SHL for details.
# SPDX-License-Identifier: SHL-0.51
    .section .text.start, "ax"
    .globl _start
_start:
    la    t0, trap
    csrw  mtvec, t0
    li    t0, 0x6600
    csrs  mstatus, t0
    li    sp, 0x200E0000
    call  main
    li    t0, 0x00300004
    sw    a0, 0(t0)
1:  j     1b
    .balign 4
trap:
    csrr  t1, mcause
    csrr  t2, mepc
    li    t0, 0x00300000
    li    t3, 0xBAD00000
    or    t1, t1, t3
    sw    t1, 0(t0)
    sw    t2, 0(t0)
    li    a0, 99
    sw    a0, 4(t0)
1:  j     1b
