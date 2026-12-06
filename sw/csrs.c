/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * The CSR and interrupt behaviour this system is supposed to have, checked on
 * the CPU. Eight things, each printing PASS or FAIL:
 *
 *   1. cycle reads. The core is built with INCLUDE_ZICNTR set, so it must.
 *   2. time traps as an illegal instruction, mcause 2.
 *   3. timeh does the same. INCLUDE_TIME_CSR is clear, so both are
 *      unimplemented and must trap rather than return a number nothing
 *      maintains. Software reads the count from the CLINT instead.
 *   4. mtime advances at CLINT_HZ, rated against cycle. This is the only
 *      check that the CLINT's tick divider and the core's clock agree: both
 *      are derived from the same 100 MHz and nothing else compares them.
 *   5. mtimecmp raises MTIP and msip raises MSIP, each reaching the handler
 *      with the right mcause.
 *   6. the PLIC's registers accept and return what is written, which is what
 *      a wrong base address or a window narrower than the device looks like.
 *   7. source 0 is pinned, in both the priority and the enable register, and
 *      the pending register ignores writes.
 *   8. a real interrupt reaches the core through the PLIC. This one needs a
 *      keypress and reports itself skipped without one; see below.
 *
 * mtvec points at csrs_trap_entry for the life of this program. See
 * csrs_trap.S for why trap.S will not do.
 */
#include <stdio.h>
#include "soc.h"

/* Written by csrs_trap_entry, read here. */
volatile unsigned trap_cause;
volatile unsigned trap_count;
extern void csrs_trap_entry(void);

/* csrr and csrw need Zicsr, which -march=rv32im has not implied since the
 * extension was split out of the base ISA. Enabled per instruction rather
 * than in the Makefile's ARCH, the same way trap.S does it. */
#define CSR_R(name) ({ unsigned v_; __asm__ volatile (                  \
        ".option push\n.option arch, +zicsr\ncsrr %0, " name "\n.option pop" \
        : "=r"(v_)); v_; })
#define CSR_W(name, val) __asm__ volatile (                             \
        ".option push\n.option arch, +zicsr\ncsrw " name ", %0\n.option pop" \
        :: "r"(val))
#define CSR_S(name, val) __asm__ volatile (                             \
        ".option push\n.option arch, +zicsr\ncsrs " name ", %0\n.option pop" \
        :: "r"(val))

#define MSTATUS_MIE (1u << 3)
#define MIE_MSIE    (1u << 3)
#define MIE_MTIE    (1u << 7)
#define MIE_MEIE    (1u << 11)

#define CAUSE_ILLEGAL     2u
#define CAUSE_SW_INT      0x80000003u
#define CAUSE_TIMER_INT   0x80000007u
#define CAUSE_EXT_INT     0x8000000Bu

#define MSIP      (*(volatile unsigned *)(CLINT_BASE + CLINT_MSIP_OFF))
#define MTIMECMPL (*(volatile unsigned *)(CLINT_BASE + CLINT_MTIMECMP_OFF))
#define MTIMECMPH (*(volatile unsigned *)(CLINT_BASE + CLINT_MTIMECMP_OFF + 4u))
#define MTIMEL    (*(volatile unsigned *)(CLINT_BASE + CLINT_MTIME_OFF))

#define UART_RX   (*(volatile unsigned *)(UART_BASE + UART_RX_OFF))
#define UART_STAT (*(volatile unsigned *)(UART_BASE + UART_STAT_OFF))

/* Long enough that a stuck mtime fails rather than hangs, short enough that a
 * working one never reaches it: at 100 MHz this is a few seconds. */
#define GUARD 50000000u

static unsigned fails;

static int report(const char *what, int ok) {
    putstr(ok ? "PASS " : "FAIL ");
    puts(what);
    if (!ok) fails++;
    return ok;
}

static void arm(void) {
    trap_count = 0;
    trap_cause = 0xFFFFFFFFu;
}

/* Wait for the handler to run, bounded so a dead interrupt fails the check
 * instead of hanging the board. */
static void wait_trap(void) {
    unsigned guard = 0;
    while (trap_count == 0 && ++guard < GUARD) ;
}

int main(void) {
    CSR_W("mtvec", (unsigned)&csrs_trap_entry);

    /* 1. cycle, which must work */
    arm();
    unsigned c0 = CSR_R("cycle");
    unsigned c1 = CSR_R("cycle");
    report("cycle reads", trap_count == 0 && c1 != c0);

    /* 2 and 3. time and timeh, which must not */
    arm();
    (void)CSR_R("time");
    if (!report("time traps", trap_count == 1 && trap_cause == CAUSE_ILLEGAL)) {
        putstr("  mcause "); puthex(trap_cause);
    }

    arm();
    (void)CSR_R("timeh");
    if (!report("timeh traps", trap_count == 1 && trap_cause == CAUSE_ILLEGAL)) {
        putstr("  mcause "); puthex(trap_cause);
    }

    /* 4. mtime against cycle. Reading mtime is a bus access, so the loop runs
     * slower than the window it is timing; the ratio is what matters.
     *
     * Bounded by GUARD like wait_trap is, so an mtime that never advances fails
     * this check instead of hanging the board. Without the bound the dm test
     * below could never be false. */
    unsigned m0 = MTIMEL;
    c0 = CSR_R("cycle");
    unsigned guard = 0;
    while ((unsigned)(MTIMEL - m0) < 2000u && ++guard < GUARD) ;
    c1 = CSR_R("cycle");
    unsigned dm = MTIMEL - m0;
    unsigned dc = c1 - c0;
    unsigned ratio = dm ? dc / dm : 0u;
    if (!report("mtime at CLINT_HZ", dm >= 2000u && ratio >= 95u && ratio <= 105u)) {
        putstr("  cycles "); puthex(dc);
        putstr("  mtime  "); puthex(dm);
        putstr("  ratio  "); puthex(ratio);
    }

    /* 5a. the timer interrupt. mtimecmp goes out of reach first, so the
     * two 32-bit stores of a 64-bit compare cannot pass through a value that
     * is already in the past. */
    MTIMECMPL = 0xFFFFFFFFu;
    MTIMECMPH = 0u;
    dev_fence();
    MTIMECMPL = MTIMEL + 1000u;   /* about 1 ms */
    dev_fence();

    arm();
    CSR_W("mie", MIE_MTIE);
    CSR_S("mstatus", MSTATUS_MIE);
    wait_trap();
    if (!report("timer interrupt", trap_count == 1 && trap_cause == CAUSE_TIMER_INT)) {
        putstr("  mcause "); puthex(trap_cause);
    }

    /* 5b. the software interrupt. MTIP is still asserted, since the handler
     * clears mie rather than the device, so mtimecmp goes out of reach again
     * before anything is re-enabled. */
    MTIMECMPL = 0xFFFFFFFFu;
    MTIMECMPH = 0xFFFFFFFFu;
    dev_fence();

    arm();
    CSR_W("mie", MIE_MSIE);
    MSIP = 1u;
    dev_fence();
    wait_trap();
    MSIP = 0u;
    dev_fence();
    if (!report("software interrupt", trap_count == 1 && trap_cause == CAUSE_SW_INT)) {
        putstr("  mcause "); puthex(trap_cause);
    }

    /* The UART's irq is !rx_fifo_empty with no enable behind it, so anything
     * already typed at the console has source 1 pending before the PLIC is
     * even looked at. Draining first makes checks 7 and 8 mean what they say:
     * nothing pending now, and check 8 waiting for a key rather than finding
     * one. */
    while (UART_STAT & UART_RX_VALID) { (void)UART_RX; }
    dev_fence();

    /* 6. the PLIC's register interface. Nothing before this has touched
     * 0x0C000000, so a wrong base or a window narrower than the device
     * decodes shows up here and nowhere else. The threshold is written
     * non-zero first and read back, because reading the reset value of zero
     * would prove nothing. */
    arm();
    PLIC_THRESHOLD = 3u;
    dev_fence();
    unsigned th = PLIC_THRESHOLD;
    PLIC_THRESHOLD = 0u;
    PLIC_PRIORITY(PLIC_SRC_UART) = 1u;
    PLIC_ENABLE = 1u << PLIC_SRC_UART;
    dev_fence();
    if (!report("plic registers", trap_count == 0 && th == 3u
                && PLIC_THRESHOLD == 0u
                && PLIC_PRIORITY(PLIC_SRC_UART) == 1u
                && PLIC_ENABLE == (1u << PLIC_SRC_UART))) {
        putstr("  threshold  "); puthex(th);
        putstr("  priority   "); puthex(PLIC_PRIORITY(PLIC_SRC_UART));
        putstr("  enable     "); puthex(PLIC_ENABLE);
    }

    /* 7. source 0, which the spec says does not exist. cva5_plic pins it in
     * two separate places: interrupt_priority[0] is cleared after every
     * write, and every enable write masks bit 0 out. The pending register has
     * no write decode at all. Bits 2 and 3 of pending are checked rather than
     * the whole word because sources 2 and 3 are held low by cva5_irq_concat
     * in this build, so they can never be set by anything but a stray write
     * landing. */
    arm();
    PLIC_PRIORITY(0) = 7u;
    PLIC_ENABLE = 0xFFFFFFFFu;
    PLIC_PENDING = 0xFFFFFFFFu;
    dev_fence();
    unsigned p0 = PLIC_PRIORITY(0), en = PLIC_ENABLE, pend = PLIC_PENDING;
    PLIC_ENABLE = 1u << PLIC_SRC_UART;      /* put it back for check 8 */
    dev_fence();
    if (!report("plic pins source 0", p0 == 0u && (en & 1u) == 0u
                && (pend & 0xCu) == 0u)) {
        putstr("  priority 0 "); puthex(p0);
        putstr("  enable     "); puthex(en);
        putstr("  pending    "); puthex(pend);
    }

    /* 8. a real interrupt, from the UART through the PLIC to the core.
     *
     * This needs a keypress, and there is no way around it. Software cannot
     * raise a PLIC source here: pending has no write decode, and sources 2
     * and 3 are tied low because their devices are not in this build. So the
     * only thing that can exercise the gateway, the priority comparison, the
     * claim and the complete is a byte genuinely arriving.
     *
     * The order at the end is the part worth getting right. The UART's source
     * is a level, so completing it while a byte is still unread hands it
     * straight back on the next claim. Drain first, then complete, and the
     * pending bit is clear afterwards; that is what the last condition
     * checks. */
    arm();
    CSR_W("mie", MIE_MEIE);
    CSR_S("mstatus", MSTATUS_MIE);
    putstr("press a key to test the PLIC... ");
    wait_trap();
    CSR_W("mie", 0u);
    puts("");

    if (trap_count == 0) {
        puts("SKIP plic delivers an interrupt, no key pressed");
    } else {
        unsigned claim = PLIC_CLAIM;
        while (UART_STAT & UART_RX_VALID) { (void)UART_RX; }
        dev_fence();
        PLIC_CLAIM = claim;                 /* complete */
        dev_fence();
        if (!report("plic delivers an interrupt",
                    trap_cause == CAUSE_EXT_INT
                    && claim == PLIC_SRC_UART
                    && (PLIC_PENDING & (1u << PLIC_SRC_UART)) == 0u)) {
            putstr("  mcause     "); puthex(trap_cause);
            putstr("  claim      "); puthex(claim);
            putstr("  pending    "); puthex(PLIC_PENDING);
        }
    }

    CSR_W("mie", 0u);

    if (fails) { putstr("FAIL csrs, failures "); puthex(fails); }
    else       { puts("PASS csrs"); }

    /* Park, so a halted CPU does not look like a crashed one in a debugger. */
    for (;;);
}
