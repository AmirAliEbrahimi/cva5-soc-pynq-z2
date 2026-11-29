# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# ============================================================================
#  make            build hello.elf and ram.mif, the image the bitstream preloads
#  make memtest    build memtest.elf
#  make csrs       build csrs.elf, the CSR and interrupt checks
#  make clean
#
#  Override on the command line, e.g. make CROSS=riscv32-unknown-elf-
# ============================================================================

ROOT      := $(abspath $(CURDIR)/..)
# The preload image generator comes from the core submodule
ELF2HW    := $(ROOT)/components/cva5/tools/elf-to-hw-init.py

CROSS     ?= riscv64-unknown-elf-
CC        := $(CROSS)gcc

ARCH      ?= rv32im
ABI       ?= ilp32
RAM_BASE  ?= 0x80000000
RAM_WORDS ?= 32768

LDSCRIPT  := fpga_link.ld
HDRS      := soc.h stdio.h
CFLAGS    := -march=$(ARCH) -mabi=$(ABI) -Os -g -ffreestanding -nostdlib -I. \
             -Wl,--build-id=none
COMMON    := crt0.S trap.S puts.c

.PHONY: all ram memtest csrs clean
all: ram

hello.elf: $(COMMON) hello.c $(HDRS) $(LDSCRIPT)
	$(CC) $(CFLAGS) -T $(LDSCRIPT) $(COMMON) hello.c -lgcc -o $@

memtest.elf: $(COMMON) memtest.c $(HDRS) $(LDSCRIPT)
	$(CC) $(CFLAGS) -T $(LDSCRIPT) $(COMMON) memtest.c -lgcc -o $@

memtest: memtest.elf

# The CSR and interrupt checks. csrs_trap.S replaces trap.S's handler for this
# program only; both are linked, and csrs.c points mtvec at the one it wants.
csrs.elf: $(COMMON) csrs.c csrs_trap.S $(HDRS) $(LDSCRIPT)
	$(CC) $(CFLAGS) -T $(LDSCRIPT) $(COMMON) csrs.c csrs_trap.S -lgcc -o $@

csrs: csrs.elf

# The image the bitstream preloads, so a freshly programmed board prints
# without a debugger. ram.sim is a by-product of the same tool.
ram: ram.mif
ram.mif: hello.elf
	@test -f $(ELF2HW) || { echo "$(ELF2HW) is missing: run 'git submodule update --init'"; exit 1; }
	python3 $(ELF2HW) $(CROSS) $(RAM_BASE) $$(( $(RAM_WORDS) * 4 )) $< ram.mif ram.sim

clean:
	rm -f *.elf *.mif *.sim *.o
