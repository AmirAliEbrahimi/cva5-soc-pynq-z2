/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * Minimal puts(): there is no libc in the toolchain. Writes to the UART at the
 * address soc.h gives, polling Tx-full before each byte so it is correct on
 * hardware and not only in simulation.
 */
#include "soc.h"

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
