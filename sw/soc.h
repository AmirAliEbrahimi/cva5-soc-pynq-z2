/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * The SoC's memory map as the hardware decodes it. This is the single source:
 * the crossbar's parameters and the OpenOCD configs must agree with it.
 */
#ifndef CVA5_SOC_H
#define CVA5_SOC_H

/* A store to a peripheral is posted, and a later load of a DIFFERENT register
 * is not held behind it: load_store_unit.sv keeps stores ordered among
 * themselves and an earlier load ahead of a later store, but does not make a
 * later load wait for an earlier store. So a read after a write to another
 * register can return the value from before the write. A write followed by a
 * read of the same address is safe, because the store queue forwards to the
 * load, which is why only cross-register checks are affected.
 *
 * `fence o,i` is the architectural answer and the core implements it. Use it
 * between a device write and a read of a different register, not after every
 * write. */
static inline void dev_fence(void) {
#ifdef __riscv
    __asm__ volatile ("fence o,i" ::: "memory");
#else
    __asm__ volatile ("" ::: "memory");
#endif
}

/* ---- Debug Module, reached over the board's USB-JTAG -------------------- */
#define DM_BASE     0x00000000u
#define ROM_BASE    0x00010000u

/* ---- CLINT, standard SiFive layout ------------------------------------- */
#define CLINT_BASE  0x02000000u
#define CLINT_MSIP_OFF     0x0000u
#define CLINT_MTIMECMP_OFF 0x4000u
#define CLINT_MTIME_OFF    0xBFF8u
#define CLINT_HZ    1000000u

/* ---- UART, register map of axi_uartlite -------------------------------- */
#define UART_BASE   0x10000000u
#define UART_RX_OFF   0x00u
#define UART_TX_OFF   0x04u
#define UART_STAT_OFF 0x08u
#define UART_CTRL_OFF 0x0Cu
#define UART_RX_VALID (1u << 0)
#define UART_TX_FULL  (1u << 3)
#define UART_CTRL_IE  (1u << 4)

/* ---- Main memory, tdp_ram inside cva5_top ------------------------------ */
#define RAM_BASE    0x80000000u
#define RAM_WORDS   32768u
#define RAM_TOP     (RAM_BASE + RAM_WORDS * 4u)

/* crt0.S places the trap vector at the base and the application entry 0x40
 * above it, so a preloaded image and one loaded over JTAG agree on both. */
#define TRAP_ENTRY  RAM_BASE
#define APP_ENTRY   (RAM_BASE + 0x40u)

/* The stack grows down from the top of memory. */
#define STACK_TOP      RAM_TOP
#define STACK_RESERVE  0x1000u

#endif /* CVA5_SOC_H */
