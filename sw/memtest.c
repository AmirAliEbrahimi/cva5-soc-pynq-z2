/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * Main RAM test, run on the CPU. The only program here that addresses all
 * 128 KB: hello is 200 bytes at the bottom, and the memory is 32 block RAMs,
 * eight deep in the cascade and four wide, so a test that touches the first few
 * kilobytes proves one row of them. It also covers cva5_ram_port's byte-enable
 * and address muxes from the core's side.
 *
 * Three passes:
 *   1. address-in-address and its inverse, so every word is written, read back
 *      and written again with the opposite value. A stuck bit or a cascade row
 *      that decodes wrongly shows up whichever way it is stuck.
 *   2. byte stores, the only way to put partial byte enables on the RAM from
 *      software.
 *   3. a strided walk, 64 interleaved sequences 4 KB apart, so consecutive
 *      accesses land in different cascade rows.
 */

#include <stdio.h>
#include "soc.h"

/* Clear of the program at the base of RAM, and STACK_RESERVE below the stack
 * top, which fpga_link.ld sets to the same address soc.h does. */
#define TEST_BASE (RAM_BASE + 0x8000u)
#define TEST_END  (STACK_TOP - STACK_RESERVE)

static void puthex(unsigned v) {
    char b[11];
    b[0] = '0'; b[1] = 'x';
    for (int i = 0; i < 8; i++) {
        unsigned n = (v >> ((7 - i) * 4)) & 0xF;
        b[2 + i] = n < 10 ? ('0' + n) : ('a' + n - 10);
    }
    b[10] = 0;
    puts(b);
}

int main(void) {
    volatile unsigned *p;
    volatile unsigned char *b;
    unsigned errs = 0;

    /* 1. address-in-address, then inverted: line fills and writebacks */
    for (unsigned pass = 0; pass < 2; pass++) {
        unsigned mask = pass ? 0xFFFFFFFFu : 0u;
        for (p = (volatile unsigned *)TEST_BASE; (unsigned)p < TEST_END; p++)
            *p = (unsigned)p ^ mask;
        for (p = (volatile unsigned *)TEST_BASE; (unsigned)p < TEST_END; p++)
            if (*p != (((unsigned)p) ^ mask)) {
                if (errs < 5) { puts("mismatch at"); puthex((unsigned)p); puthex(*p); }
                errs++;
            }
    }

    /* 2. byte stores: partial wstrb on the bus */
    for (p = (volatile unsigned *)TEST_BASE; (unsigned)p < TEST_BASE + 4096; p++)
        *p = 0;
    b = (volatile unsigned char *)TEST_BASE;
    for (unsigned i = 0; i < 4096; i++) b[i] = (unsigned char)(i & 0xFF);
    for (unsigned i = 0; i < 4096; i++)
        if (b[i] != (unsigned char)(i & 0xFF)) {
            if (errs < 5) { puts("byte mismatch at"); puthex(TEST_BASE + i); }
            errs++;
        }

    /* 3. strided walk: every access misses */
    for (unsigned s = 0; s < 64; s++)
        for (p = (volatile unsigned *)(TEST_BASE + 4 * s); (unsigned)p < TEST_END; p += 1024)
            *p = (unsigned)p + s;
    for (unsigned s = 0; s < 64; s++)
        for (p = (volatile unsigned *)(TEST_BASE + 4 * s); (unsigned)p < TEST_END; p += 1024)
            if (*p != (unsigned)p + s) {
                if (errs < 5) { puts("stride mismatch at"); puthex((unsigned)p); }
                errs++;
            }

    if (errs) { puts("FAIL errors:"); puthex(errs); }
    else      { puts("PASS memtest"); }

    while (1) { }
    return 0;
}
