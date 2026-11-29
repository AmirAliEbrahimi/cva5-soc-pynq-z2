/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * Minimal puts(): there is no libc in the toolchain. Writes to the UART at the
 * address soc.h gives, polling Tx-full before each byte so it is correct on
 * hardware and not only in simulation.
 */
#include "soc.h"
#include "stdio.h"

#define UART_TX   (*(volatile unsigned int *)(UART_BASE + UART_TX_OFF))
#define UART_STAT (*(volatile unsigned int *)(UART_BASE + UART_STAT_OFF))

static void uart_putc(char c) {
    while (UART_STAT & UART_TX_FULL) ;   /* wait for room in the Tx FIFO */
    UART_TX = (unsigned char)c;
}

/* puts without the newline, so a caller printing a label and then a value does
 * not need a buffer of its own. */
int putstr(const char *s) {
    while (*s) uart_putc(*s++);
    return 0;
}

int puts(const char *s) {
    putstr(s);
    uart_putc('\n');
    return 0;
}

/* Here rather than inside one program because two of them want it, and with no
 * libc the alternative is a third copy. */
void puthex(unsigned v) {
    char b[11];
    b[0] = '0'; b[1] = 'x';
    for (int i = 0; i < 8; i++) {
        unsigned n = (v >> ((7 - i) * 4)) & 0xF;
        b[2 + i] = n < 10 ? ('0' + n) : ('a' + n - 10);
    }
    b[10] = 0;
    puts(b);
}
