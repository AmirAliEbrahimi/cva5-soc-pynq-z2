# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#==============================================================================
# SPI pin constraints for the CVA5 SoC on the PYNQ-Z2
#==============================================================================

# Added only when scripts/soc_config.tcl sets INCLUDE_SPI, because these
# constraints name ports that do not exist otherwise and get_ports on a missing
# port fails the run.

# ---- SPI on the Arduino shield header --------------------------------------
# Clock, MOSI and MISO take the board's dedicated SPI nets (the shield's ICSP
# header); the four chip selects take the Arduino slave-select net and three
# digital pins, which is how a multi-device shield is normally wired.
#
#   spi_sck     ck_sck   H15   Sch=sck
#   spi_mosi    ck_mosi  T12   Sch=ar_mosi_r
#   spi_miso    ck_miso  W15   Sch=miso
#   spi_csn[0]  ck_ss    F16   Sch=ss          (Arduino D10 / SS)
#   spi_csn[1]  ar[9]    V18                   D9
#   spi_csn[2]  ar[8]    V17                   D8
#   spi_csn[3]  ar[7]    U17                   D7
#
# For the loopback test in sw/spi.c, jumper MOSI to MISO on the ICSP header.
# No device is needed, and it proves the receive path as well as the transmit
# one.
set_property -dict { PACKAGE_PIN H15 IOSTANDARD LVCMOS33 } [get_ports spi_sck]
set_property -dict { PACKAGE_PIN T12 IOSTANDARD LVCMOS33 } [get_ports spi_mosi]
set_property -dict { PACKAGE_PIN W15 IOSTANDARD LVCMOS33 } [get_ports spi_miso]
set_property -dict { PACKAGE_PIN F16 IOSTANDARD LVCMOS33 } [get_ports {spi_csn[0]}]
set_property -dict { PACKAGE_PIN V18 IOSTANDARD LVCMOS33 } [get_ports {spi_csn[1]}]
set_property -dict { PACKAGE_PIN V17 IOSTANDARD LVCMOS33 } [get_ports {spi_csn[2]}]
set_property -dict { PACKAGE_PIN U17 IOSTANDARD LVCMOS33 } [get_ports {spi_csn[3]}]

# No create_clock on spi_sck.
#
# It looks like a clock and is not one in this design's sense: axi_spi_master
# divides the 100 MHz system clock down by a value software writes to CLKDIV,
# so there is no single frequency to declare, and nothing in the design is
# clocked from it. It is a divided serial clock on its way to a pin, which the
# timer sees as an ordinary data path off the system clock, and that is what
# needs to be met. rtl/axi/cva5_spi_axi.sv's port comment has the matching
# reason the port is named sck rather than spi_clk.
#
# The same goes for spi_mosi, spi_miso and spi_csn: source-synchronous output
# delay and input setup against spi_sck would be the constraints a real
# off-board device needs, and they would need that device's numbers. The
# loopback jumper closes the path on the header, so for bring-up there is
# nothing off-board to meet.
