/* SPDX-License-Identifier: Apache-2.0 */

    .text
    .globl _start
_start:
    li s0, 0x10000000
    li t0, 1
    sb t0, 24(s0)                 /* Blue while the diagnostics run. */
    li a0, 'S'
    jal putc

    /* Check byte, halfword and word stores on the same word. */
    li s4, 6
    li s1, 0x800003fc
    li t0, 0x89abcdef
    sw t0, 0(s1)
    lw t1, 0(s1)
    bne t0, t1, fail
    li s4, 5
    li t0, 0x32
    sb t0, 1(s1)
    lbu t1, 1(s1)
    bne t0, t1, fail
    li t0, 0x7654
    sh t0, 2(s1)
    lhu t1, 2(s1)
    bne t0, t1, fail
    lw t1, 0(s1)
    li t0, 0x765432ef
    bne t0, t1, fail

    /* Exercise the next page and both ends of the 8 MiB chip. */
    li s4, 3
    li s2, 0x807ffffc
    li s3, 0x80000000
    not t0, t0
    sw t0, 4(s1)
    sw s2, 0(s2)
    sw s3, 0(s3)
    lw t1, 4(s1)
    bne t0, t1, fail
    lw t1, 0(s2)
    bne s2, t1, fail
    lw t1, 0(s3)
    bne s3, t1, fail

    /* Execute two instructions copied into PSRAM. */
    li s4, 7
    la t0, ram_code
    lw t1, 0(t0)
    lw t2, 4(t0)
    sw t1, 16(s3)
    sw t2, 20(s3)
    fence.i
    addi t0, s3, 16
    jalr ra, 0(t0)
    li t1, 0x55a
    bne t0, t1, fail

    li a0, 'P'
    li t0, 2
    sb t0, 24(s0)                 /* Green after all checks. */
    j finish
fail:
    sb s4, 24(s0)                 /* The color identifies which group failed. */
    li a0, 'F'
finish:
    jal putc
    li a0, '\n'
    jal putc
1:  lbu t0, 20(s0)
    andi t0, t0, 0x20
    beqz t0, 1b
    .word 0                       /* Halt once the last UART byte has left. */

putc:
    lbu t0, 20(s0)
    andi t0, t0, 0x20
    beqz t0, putc
    sb a0, 0(s0)
    ret

ram_code:
    li t0, 0x55a
    ret
