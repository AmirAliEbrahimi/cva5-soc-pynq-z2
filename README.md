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

## Licence

Solderpad Hardware License 2.1, matching CVA5, with the SPDX identifier
`Apache-2.0 WITH SHL-2.1`. Solderpad 2.1 is a wraparound on the Apache License
2.0 and incorporates it by reference, so both texts are here: `LICENSE` and
`LICENSE-Apache-2.0`. The licence also permits you to take the work under plain
Apache 2.0 instead. Third-party components are listed in `NOTICE`.
