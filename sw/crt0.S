/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * Startup. _start sits at RAM_BASE + 0x40 because the first 0x40 bytes hold the
 * trap handler: see trap.S and fpga_link.ld, which places both and asserts
 * their addresses.
 */

    .section .text.init
    .globl _start
_start:
    la   sp, _stack_top
    la   t0, __bss_start
    la   t1, __bss_end
1:  bgeu t0, t1, 2f
    sw   zero, 0(t0)
    addi t0, t0, 4
    j    1b
2:  call main
3:  j    3b
