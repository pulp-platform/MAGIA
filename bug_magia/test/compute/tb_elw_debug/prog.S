# Program: a debug halt or single steps on cv.elw, STEP is set by the build
    .option norelax
    .text
    .globl _start
_start:
    j main
    .org 0x100
main:
    li s0, 0x3800
    li s1, 0x3F00
    li a0, 0
    li t0, LOOP
1:  addi t0, t0, -1
    bnez t0, 1b
    .globl elw
    .balign 4
elw:
    .insn i 0x0b, 3, a1, s1, 0 # cv.elw a1, 0(s1)
after:
    addi a0, a0, 1
    addi a0, a0, 1
    addi a0, a0, 1
    li t1, 1
    sw t1, 0(s0)
1:  j 1b
    .org 0x800
# Debug handler: log dcsr and dpc, keep single step on for the first STEP entries
    csrw 0x7b2, t0
    csrw 0x7b3, t1
    lw t0, 4(s0)
    slli t1, t0, 3
    add t1, t1, s0
    csrr t0, 0x7b0
    sw t0, 8(t1)
    csrr t0, 0x7b1
    sw t0, 12(t1)
    lw t0, 4(s0)
    addi t0, t0, 1
    sw t0, 4(s0)
    li t1, STEP
    csrci 0x7b0, 4
    bge t0, t1, 1f
    csrsi 0x7b0, 4
1:  csrr t0, 0x7b2
    csrr t1, 0x7b3
    dret
