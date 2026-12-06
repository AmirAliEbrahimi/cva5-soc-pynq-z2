/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * Application image for the PYNQ-Z2: runs from main RAM, 128 KB at 0x8000_0000.
 *
 * The layout is a contract with the hardware in two places:
 *
 *   RAM_BASE + 0x00   the trap handler. RESET_TVEC points here, because nothing
 *                     writes mtvec and the Debug Module occupies 0x0000_0000,
 *                     so a trap must not be left to go there. trap.S provides
 *                     it and every image links it.
 *   RAM_BASE + 0x40   _start, from crt0.S, where RESET_VEC points.
 *
 * The ASSERTs below keep those from drifting: add enough to the handler and the
 * link fails, rather than the board jumping into the middle of it.
 */
OUTPUT_ARCH("riscv")
ENTRY(_start)
MEMORY { RAM (rwxai) : ORIGIN = 0x80000000, LENGTH = 128K }
SECTIONS {
  /* The build-id note is ALLOC and the first bytes of this region must be the
     trap handler, so drop anything that would be placed ahead of the code. */
  /DISCARD/ : { *(.note*) *(.comment*) *(.riscv.attributes) }

  /* The handler, padded out so _start lands at +0x40. */
  .trap ORIGIN(RAM) : {
    KEEP(*(.trap))
    . = 0x40;
  } > RAM

  .text : { *(.text.init) *(.text*) *(.rodata*) *(.srodata*) . = ALIGN(4); } > RAM
  .data : { *(.data*) *(.sdata*) . = ALIGN(4); } > RAM
  /* __bss_end is aligned up because crt0.S clears this region a word at a
     time: an unaligned end would have it store past the last byte. */
  .bss (NOLOAD) : {
    __bss_start = .; *(.bss*) *(.sbss*) *(COMMON); . = ALIGN(4); __bss_end = .;
  } > RAM
  . = ALIGN(16);
  _stack_top = ORIGIN(RAM) + LENGTH(RAM);
}

ASSERT(trap_entry == ORIGIN(RAM),
  "trap_entry must be at RAM_BASE: RESET_TVEC is a hardware parameter")
ASSERT(_start == ORIGIN(RAM) + 0x40,
  "_start must be at RAM_BASE + 0x40: RESET_VEC is a hardware parameter")
