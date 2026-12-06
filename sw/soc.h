/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * The SoC's memory map as the hardware decodes it. This is the single source:
 * the crossbar's parameters and the OpenOCD configs must agree with it.
 *
 * Every window the crossbar decodes, from rtl/axi/cva5_axi_xbar.sv's defaults,
 * whether or not scripts/soc_config.tcl builds the device behind it:
 *
 *   0x0200_0000   64 KB   CLINT
 *   0x0C00_0000   64 MB   PLIC
 *   0x1000_0000   64 KB   UART
 *   0x2000_0000    8 MB   SPI
 *   0x2800_0000    4 KB   I2C
 *   0x5000_0000    4 KB   accelerator
 *
 * Only the ones this file goes on to define have register maps here. The rest
 * have no device yet, and soc_config.tcl closes their windows so an access
 * takes a bus error rather than stalling, so there is nothing for software to
 * address and a base address alone would invite it to try.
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

/* ---- PLIC, standard RISC-V layout -------------------------------------- */
/* The same map QEMU's virt machine and SiFive parts use. One context, hart 0
 * in M-mode, so the per-context strides never come up here.
 *
 * Three things must be true at once before eip reaches mip.MEIP: the source is
 * pending, it is enabled, and its priority is STRICTLY above the threshold.
 * Priority 0 therefore never interrupts, whatever the threshold is.
 *
 * A level-sensitive source that is still asserted goes straight back to
 * pending when it is completed. Quiet the device first, then write complete,
 * or the same source is handed back on the next claim. The UART's irq is
 * !rx_fifo_empty, so quieting it means reading the byte. */
#define PLIC_BASE   0x0C000000u
#define PLIC_PRIORITY_OFF(src) (4u * (src))
#define PLIC_PENDING_OFF   0x001000u
#define PLIC_ENABLE_OFF    0x002000u
#define PLIC_THRESHOLD_OFF 0x200000u
#define PLIC_CLAIM_OFF     0x200004u

#define PLIC_PRIORITY(src) (*(volatile unsigned int *)(PLIC_BASE + PLIC_PRIORITY_OFF(src)))
#define PLIC_PENDING       (*(volatile unsigned int *)(PLIC_BASE + PLIC_PENDING_OFF))
#define PLIC_ENABLE        (*(volatile unsigned int *)(PLIC_BASE + PLIC_ENABLE_OFF))
#define PLIC_THRESHOLD     (*(volatile unsigned int *)(PLIC_BASE + PLIC_THRESHOLD_OFF))
#define PLIC_CLAIM         (*(volatile unsigned int *)(PLIC_BASE + PLIC_CLAIM_OFF))

/* Sources, numbered from 1. Source 0 does not exist and the hardware pins its
 * priority and enable bit low, as the spec requires.
 *
 * These numbers are the bit order cva5_irq_concat is wired in, src1 to
 * irq_srcs[0] which is source 1, so the two files have to agree. See the PLIC
 * section of scripts/pynq_z2_sys.tcl.
 *
 * They do not change with scripts/soc_config.tcl. A build without the SPI
 * still calls the accelerator source 3, because numbering that shifted with
 * the configuration would mean a program built against one bitstream
 * attributing an interrupt to the wrong device in another. A source whose
 * device is absent simply never fires. */
#define PLIC_SRC_UART      1u
#define PLIC_SRC_SPI       2u
#define PLIC_SRC_ACCEL     3u
#define PLIC_NUM_SOURCES   3u

/* ---- UART, register map of axi_uartlite -------------------------------- */
#define UART_BASE   0x10000000u
#define UART_RX_OFF   0x00u
#define UART_TX_OFF   0x04u
#define UART_STAT_OFF 0x08u
#define UART_RX_VALID (1u << 0)
#define UART_TX_FULL  (1u << 3)
/* Three registers, not axi_uartlite's four. cva5_uart keeps that map's
 * addresses and status bit positions, but lowRISC's core behind it implements
 * only receive, transmit and status: there is nothing at 0x0C and a write
 * there is dropped.
 *
 * So there is no interrupt enable in the device. irq is !rx_fifo_empty and is
 * asserted whenever an unread byte is waiting, whatever software has done.
 * Masking belongs to the core, through mie.MEIE, and with a PLIC to its
 * enable bit and threshold as well. */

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
