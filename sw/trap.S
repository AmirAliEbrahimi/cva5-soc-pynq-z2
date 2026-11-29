/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * The trap handler. Nothing here writes mtvec, so the core's RESET_TVEC is the
 * trap vector for the life of the program, and with the Debug Module at
 * 0x0000_0000 it cannot be left at its reset value of zero or every trap would
 * jump into the debug ROM. RESET_TVEC therefore points at the base of RAM and
 * this must be the first thing in the image; fpga_link.ld places and asserts it.
 */

    .section .trap, "ax"
    /* csrr needs Zicsr, which -march=rv32im has not implied since the extension
     * was split out of the base ISA. Enabled here rather than in the Makefile's
     * ARCH so it reaches only this handler. */
    .option push
    .option arch, +zicsr
    .globl trap_entry
trap_entry:
    /* Park, with the cause where a debugger can read it: t0 = mcause,
     * t1 = mepc, t2 = mtval.
     *
     * Deliberately no printing. A trap can arrive with a broken stack or before
     * the UART is usable, and a handler that faults while reporting a fault
     * tells you nothing. */
    csrr t0, mcause
    csrr t1, mepc
    csrr t2, mtval
1:  j    1b
    .option pop
