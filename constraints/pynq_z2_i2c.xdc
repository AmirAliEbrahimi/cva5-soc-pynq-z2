# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#==============================================================================
# I2C pin constraints for the CVA5 SoC on the PYNQ-Z2
#==============================================================================

# Added only when scripts/soc_config.tcl sets INCLUDE_I2C, because these
# constraints name ports that do not exist otherwise and get_ports on a missing
# port fails the run.

# ---- I2C on the Arduino shield header --------------------------------------
# Balls read off the TUL R12 schematic rather than a master XDC:
#
#   i2c_scl_io   AR_SCL   P16   IO_L24N_T3_34   sheet 11; J3 pin 9
#   i2c_sda_io   AR_SDA   P15   IO_L24P_T3_34   sheet 11; J3 pin 10
#
# The _io suffix is Vivado's, not ours. These two pins come out of one external
# IIC interface port named i2c (see scripts/pynq_z2_sys.tcl), and the wrapper
# generator names each inout it creates <port>_<line>_io. That script prints
# the inout names it actually produced and errors if these two are not among
# them, so a naming change in some other Vivado version is caught there with
# the real names in hand rather than here as a bare missing-port error.
#
# Both lines are open drain and both need pull-ups. The board has them, R49 and
# R50, 2.2k to 3V3, so no external parts are needed to talk to a shield.
#
# No bus-contention risk from leaving these driven: the IOBUF in the generated
# wrapper is driven by the core's t/o pair, which releases the line (drives the
# T pin high) whenever it is not pulling it low.
set_property -dict { PACKAGE_PIN P16 IOSTANDARD LVCMOS33 } [get_ports i2c_scl_io]
set_property -dict { PACKAGE_PIN P15 IOSTANDARD LVCMOS33 } [get_ports i2c_sda_io]

# No create_clock on SCL, for the same reason the SPI's sck has none: it is
# generated in the fabric by a prescaler off the 100 MHz system clock, nothing
# in the design is clocked from it, and software sets the rate at runtime so
# there is no one frequency to declare. See constraints/pynq_z2_spi.xdc.
#
# I2C is also far slower than anything the timer would struggle with: at the
# default prescaler SCL is 100 kHz, four orders of magnitude off the system
# clock, and the core samples the lines on its own clock.
