# cva5-soc-pynq-z2

A minimal SoC around the [CVA5](https://github.com/AmirAliEbrahimi/cva5) RISC-V
core for the PYNQ-Z2 (xc7z020clg400-1) at 100 MHz, built from open hardware.

Its purpose is to bring up and confirm the features that fork adds to the core:
RISC-V external debug support, and reporting `time`/`timeh` as unimplemented
when `INCLUDE_TIME_CSR` is clear.

The system is the core running from block memory, a UART, a CLINT, an AXI4-Lite
crossbar, and a RISC-V debug module reached over the board's USB-JTAG. The only
Xilinx primitives are the two with no alternative: the MMCM inside `clk_wiz`,
and the `BSCANE2` JTAG tap.

## Sources

    git clone --recurse-submodules https://github.com/AmirAliEbrahimi/cva5-soc-pynq-z2

`components/cva5` and everything under `third_party/` are required. Submodules
added later, such as QEMU and the hls4ml accelerator, are optional: leaving one
uninitialized gives a smaller system rather than a build failure.

## Build

Needs Vivado 2025.1 on `PATH`, the
[PYNQ-Z2 board files](https://github.com/Digilent/vivado-boards), and a RISC-V
toolchain.

    tools/build-bitstream.sh

Every run starts clean. It deletes `vivado/` and `build/`, rebuilds the preload
image from `sw/`, packages the IPs, creates the block design, and runs
synthesis and implementation. About twenty minutes, leaving:

    build/soc.bit           the bitstream
    build/timing.rpt        post-route timing summary
    build/utilization.rpt   post-route utilisation
    build/bus_skew.rpt      skew across the JTAG clock-domain crossing
    build/<stage>.log       one Vivado log per stage

No implementation strategy is set. The default closes timing at 100 MHz, and a
design that needs a tuned strategy to close timing has a problem belonging in
the RTL or the constraints rather than in a build script. If timing is missed
the script fails, but only after the bitstream and the reports are on disk, so
there is always something to look at.

## Running it

The console is an external 3.3 V USB-UART adapter on PMOD JA at 115200 8N1.
The board's own USB-UART belongs to the PS and is not wired to the PL, so it is
not this design's console. Pins and wiring are in
`constraints/pynq_z2_cva5.xdc`.

Slide switch SW0 is the reset: up runs, down holds reset asserted.

`sw/ram.mif` is built into the bitstream from `sw/hello.c`, so a freshly
programmed board prints without a debugger attached.

## Programs

Three, all in `sw/`, all built with `make -C sw`:

- `hello.c` prints one line and parks. This is the image the bitstream
  preloads, so it is what runs on a board nobody has loaded anything into.
- `memtest.c` walks all 128 KB in three passes: address-in-address and its
  inverse, byte stores, and a strided walk that lands in different block RAM
  cascade rows. `make memtest`.
- `csrs.c` checks the CSR and interrupt behaviour on the CPU: that `cycle`
  reads, that `time` and `timeh` trap with mcause 2, that `mtime` advances at
  `CLINT_HZ` when rated against `cycle`, and that the timer and software
  interrupts arrive with the right mcause. `make csrs`.

`csrs` is the one that confirms this core is built the way the system assumes.
`INCLUDE_ZICNTR` is set and `INCLUDE_TIME_CSR` is clear, so a counter that
reads and a timer CSR that traps are two halves of the same decision, and the
`mtime` against `cycle` ratio is the only check that the CLINT's tick divider
and the core's clock agree.

## Debug

To load a program and run it with no debugger attached:

    tools/load.sh sw/csrs.elf

Add `-s` to leave the core halted at the entry point instead, which is how to
hand it to a debugger afterwards.

For an interactive session, OpenOCD in one terminal:

    openocd -f openocd/pynq-z2-jtag.cfg -f openocd/cva5-pynq-z2.cfg

and gdb in another:

    riscv64-unknown-elf-gdb sw/csrs.elf -ex "target extended-remote :3333"

Halt, continue, single-step, breakpoints, register access and `load` over the
debug module's system bus all work. JTAG costs no pins: the debug transport
sits on the FPGA's own `BSCANE2` primitives and reaches the host over the
board's USB-JTAG. OpenOCD claims the adapter exclusively, so `tools/load.sh`
and an interactive session cannot run at the same time.

To restart a program:

    monitor reset halt
    maintenance flush register-cache
    continue

The flush matters. `ndmreset` resets the core but not the peripherals, the
debug module or main memory, so the core comes back through the boot ROM and
re-runs what is already loaded. A program that uses the CLINT or the PLIC puts
them into a known state itself rather than trusting the reset. gdb caches
registers and writes them back when it resumes, so without the flush it
restores the pre-reset PC and the program carries on instead of restarting,
which looks exactly like a reset that did nothing. The same cache is why gdb's
`info registers` and OpenOCD's `monitor reg` can disagree right after any
`monitor` command.

## Licence

Solderpad Hardware License 2.1, matching CVA5, with the SPDX identifier
`Apache-2.0 WITH SHL-2.1`. Solderpad 2.1 is a wraparound on the Apache License
2.0 and incorporates it by reference, so both texts are here: `LICENSE` and
`LICENSE-Apache-2.0`. The licence also permits you to take the work under plain
Apache 2.0 instead. Third-party components are listed in `NOTICE`.
