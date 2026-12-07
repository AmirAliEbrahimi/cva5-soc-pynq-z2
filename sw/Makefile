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
HDRS      := soc.h stdio.h mip.h
# --no-warn-rwx-segments: the image is one LOAD segment marked RWX, and that is
# an accurate description of this hardware. Main memory is a single tdp_ram
# with no MMU and no protection unit, so there is nothing that could enforce a
# split between executable and writable; the warning is aimed at hosted systems
# where W^X means something. Separate PHDRS would only make the linker script
# say something the hardware does not do.
#
# -msmall-data-limit=0: nothing here sets gp. The small-data sections exist in
# fpga_link.ld and GCC would put anything under eight bytes in them, but a
# gp-relative access needs gp loaded and crt0.S does not load it. That has been
# safe only by accident: the linker relaxes an absolute access to a gp-relative
# one solely when __global_pointer$ is defined, and nothing defines it. Turning
# small data off removes the dependency rather than relying on a symbol's
# absence. Defining __global_pointer$ and loading it in crt0.S is the other
# answer, and costs an instruction at every startup for no gain at this size.
CFLAGS    := -march=$(ARCH) -mabi=$(ABI) -Os -g -ffreestanding -nostdlib -I. \
             -msmall-data-limit=0 \
             -Wl,--build-id=none -Wl,--no-warn-rwx-segments
COMMON    := crt0.S trap.S puts.c

.PHONY: all ram memtest csrs spi i2c clean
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

# The SPI checks. No trap handler: it polls mip rather than enabling mie, so
# trap.S's park-forever handler is all it needs. The loopback half wants MOSI
# jumpered to MISO on the ICSP header; see the note at the top of spi.c.
spi.elf: $(COMMON) spi.c $(HDRS) $(LDSCRIPT)
	$(CC) $(CFLAGS) -T $(LDSCRIPT) $(COMMON) spi.c -lgcc -o $@

spi: spi.elf

# The I2C checks. Registers and a bus scan; no trap handler and no mip, since
# this master has no interrupt at all. With nothing attached the scan finds
# nothing and passes, having checked what it can; see the note at the top of
# i2c.c for the no-wires fixture that proves the pins.
i2c.elf: $(COMMON) i2c.c $(HDRS) $(LDSCRIPT)
	$(CC) $(CFLAGS) -T $(LDSCRIPT) $(COMMON) i2c.c -lgcc -o $@

i2c: i2c.elf

# The image the bitstream preloads, so a freshly programmed board prints
# without a debugger. ram.sim is a by-product of the same tool.
ram: ram.mif
ram.mif: hello.elf
	@test -f $(ELF2HW) || { echo "$(ELF2HW) is missing: run 'git submodule update --init'"; exit 1; }
	python3 $(ELF2HW) $(CROSS) $(RAM_BASE) $$(( $(RAM_WORDS) * 4 )) $< ram.mif ram.sim

clean:
	rm -f *.elf *.mif *.sim *.o
