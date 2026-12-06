/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * The trap handler csrs.c installs in mtvec for the life of that program.
 * trap.S parks on purpose, which is right for an unexpected fault and useless
 * for a test that deliberately provokes one.
 *
 * Exceptions resume at mepc + 4. That is correct here only because every
 * exception this test provokes is a 4-byte instruction it means to skip, and
 * the build is rv32im with no compressed instructions.
 *
 * Interrupts resume at mepc unchanged, after clearing mie. Clearing the enable
 * rather than the device register silences whichever source fired without
 * putting the CLINT's addresses in this file, and csrs.c re-enables what it
 * needs before the next check.
 */

    .section .text
    .option push
    /* csrr and csrw need Zicsr, which -march=rv32im has not implied since the
     * extension was split out of the base ISA. Enabled here rather than in the
     * Makefile's ARCH so it reaches only this handler, as trap.S does. */
    .option arch, +zicsr
    .globl csrs_trap_entry
    .balign 4                   /* mtvec direct mode needs the low two bits clear */
csrs_trap_entry:
    /* 16 rather than the 12 these three registers need: the ABI wants the stack
     * 16-byte aligned, and nothing is gained by being the one frame that is
     * not. */
    addi sp, sp, -16
    sw   t0, 0(sp)
    sw   t1, 4(sp)
    sw   t2, 8(sp)

    csrr t0, mcause
    la   t1, trap_cause
    sw   t0, 0(t1)
    la   t1, trap_count
    lw   t2, 0(t1)
    addi t2, t2, 1
    sw   t2, 0(t1)

    bltz t0, 1f                 /* mcause bit 31 set: interrupt, not exception */

    csrr t1, mepc               /* exception: step over the faulting instruction */
    addi t1, t1, 4
    csrw mepc, t1
    j    2f

1:  csrw mie, zero              /* interrupt: silence every source */

2:  lw   t0, 0(sp)
    lw   t1, 4(sp)
    lw   t2, 8(sp)
    addi sp, sp, 16
    mret
    .option pop
