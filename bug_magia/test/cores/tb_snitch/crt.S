# The dispatcher of spatz_crt0.S with an empty task: each task starts the next request after irq_delay cycles, 6 tasks end the test
    .section .text.start, "ax"
    .globl _start
_start:
    la t0, trap
    csrw mtvec, t0
    li s0, 0x00300008
    li s1, 0x20001000
    li s2, 0x00300010
    li s3, 0
    li t0, 0x800
    csrs mie, t0
    csrsi mstatus, 8
    li t1, 2
    sw t1, 0(s0)
    wfi
    sw zero, 0(s2)
    sw zero, 4(s2)
loop:
    wfi
    j loop
    .balign 4
trap:
    sw zero, 0(s0)
    lw t1, 0(s0)
    addi s3, s3, 1
    li t1, 6
    beq s3, t1, end
    li t1, 2
    sw zero, 8(s2)
    sw t1, 0(s0)
    sw zero, 12(s2)
    mret
end:
    li t0, 0x00300004
    sw zero, 0(t0)
1:  j 1b
    .section .data
    .word 0
