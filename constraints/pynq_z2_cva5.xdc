# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#==============================================================================
# Pin constraints for the CVA5 SoC on the PYNQ-Z2
#==============================================================================

# Pins only. The 125 MHz system clock (clk_in1) and its create_clock come from
# the PYNQ-Z2 board file through the board automation, so the clock pin is
# deliberately not constrained here. Adding it double-constrains the clock.
#
# The debug module's JTAG clock and its clock-domain crossing are in
# pynq_z2_jtag.xdc, which is implementation only because everything in it names
# a cell inside cva5_top, a black box during top-level synthesis.

# ---- Reset: slide switch SW0, active low ----------------------------------
# Switch up is run, switch down holds reset asserted.
set_property -dict { PACKAGE_PIN M20 IOSTANDARD LVCMOS33 } [get_ports reset_sw] ;# SW0

# ---- UART on PMOD JA ------------------------------------------------------
# The board's USB-UART belongs to the PS, so the console is an external 3.3 V
# USB-UART adapter on PMOD JA. Cross the lines: FPGA uart_tx to adapter RX,
# FPGA uart_rx from adapter TX, and tie the adapter ground to a PMOD GND pin.
#
# Set the terminal to 115200 8N1. That is cva5_uart's BAUD_RATE default and the
# block design does not override it.
set_property -dict { PACKAGE_PIN Y18 IOSTANDARD LVCMOS33 } [get_ports uart_tx] ;# JA1
set_property -dict { PACKAGE_PIN Y19 IOSTANDARD LVCMOS33 } [get_ports uart_rx] ;# JA2
