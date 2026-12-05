# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#==============================================================================
# What goes in the SoC.
#
# Edit this file and rebuild. scripts/pynq_z2_sys.tcl reads it, and it is
# committed, so the repository always records what the last bitstream held.
#
# Every peripheral here has a window in the crossbar's address map whether or
# not it is built, because the map is fixed in the crossbar's parameters and
# sw/soc.h describes all of it. A peripheral switched off has its window closed
# as well, so an access to its address takes a bus error rather than stalling.
#==============================================================================

# The platform interrupt controller. With it, device interrupts are collected
# here and arrive at the core as one external interrupt. Without it the UART's
# interrupt goes straight to that line and there is nothing to aggregate a
# second source with.
set INCLUDE_PLIC 0

# The SPI controller, brought out to the Arduino header.
set INCLUDE_SPI 0

# The I2C controller, brought out to the Arduino header.
set INCLUDE_I2C 0

# The hls4ml accelerator and the DMA that feeds it. Its IP is generated outside
# this repository, so this cannot be turned on until that exists.
set INCLUDE_ACCEL 0
