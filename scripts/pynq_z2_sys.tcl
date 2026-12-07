# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#==============================================================================
# CVA5 SoC block design for the PYNQ-Z2
#
# A CVA5 (RISC-V) soft SoC that runs from block memory inside the core, with a
# UART for the console and a CLINT for the timer and software interrupts. One
# slide switch (SW0) drives the system reset. The debug module is inside
# cva5_top and reaches the host through the FPGA's own BSCANE2 tap, so JTAG
# costs no pins.
#
# Build order, from the repository root:
#   make -C sw ram
#   vivado -mode batch -source scripts/package_as_ip_pynq_z2.tcl
#   vivado -mode batch -source scripts/package_openhw_ips.tcl
#   vivado -mode batch -source scripts/pynq_z2_sys.tcl
#
# Then open ./vivado/CVA5BD/CVA5BD.xpr and run synthesis and implementation.
#
# Install the PYNQ-Z2 board files before running:
#   https://github.com/Digilent/vivado-boards
#==============================================================================

# ---- What is in this build -------------------------------------------------
# scripts/soc_config.tcl holds one switch per optional peripheral. It is a
# committed file rather than a command-line option so the repository records
# what the last bitstream contained.
source scripts/soc_config.tcl

# ---- Project --------------------------------------------------------------
create_project -force -part xc7z020clg400-1 CVA5BD ./vivado/CVA5BD
set_property board_part tul.com.tw:pynq-z2:part0:1.0 [current_project]
set_property ip_repo_paths [list ./vivado/ip_repo ./vivado/ip_repo_openhw] \
    [current_project]
update_ip_catalog

create_bd_design "soc"

# ---- UART -----------------------------------------------------------------
# The board's USB-UART bridge is wired to the PS on MIO, not to the PL, so the
# PL UART comes out as external pins and goes to a PMOD. See the XDC.
#
# cva5_uart is lowRISC's UART behind an AXI4-Lite adapter. It keeps
# axi_uartlite's register map, so sw/soc.h needs no change for it. The baud
# rate is a module parameter rather than an IP setting, and its default is
# 115200. Nothing here overrides it, so the terminal wants 115200 8N1.
create_bd_cell -type ip -vlnv xilinx.com:user:cva5_uart:1.0 cva5_uart_0
make_bd_pins_external -name uart_tx [get_bd_pins cva5_uart_0/tx]
make_bd_pins_external -name uart_rx [get_bd_pins cva5_uart_0/rx]

# ---- Reset ----------------------------------------------------------------
# The polarity of the external reset is declared on the port below, not here.
# proc_sys_reset's C_EXT_RESET_HIGH is read-only in Vivado 2025.1, since it
# takes its polarity by propagation from whatever drives ext_reset_in, so
# setting it directly fails:
#
#   CRITICAL WARNING: [BD 41-737] Cannot set the parameter C_EXT_RESET_HIGH on
#                     /proc_sys_reset_0. It is read-only.
#
# It failed silently in the way that mattered. The design still came up active
# low, because the same net drives clk_wiz_0/resetn and that pin's polarity
# propagated into the port, so the whole reset chain took its sense from the
# clk_wiz connection. That is not something to leave implicit.
create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 proc_sys_reset_0

# ---- Clock ----------------------------------------------------------------
create_bd_cell -type ip -vlnv xilinx.com:ip:clk_wiz:6.0 clk_wiz_0
# Active-low reset to match. This renames the port from 'reset' to 'resetn'.
set_property -dict [list CONFIG.RESET_TYPE {ACTIVE_LOW}] [get_bd_cells clk_wiz_0]
# The board rule creates the sys_clock port and then sets its frequency, and
# complains about its own intermediate step on the way:
#
#   WARNING: [BD 5-670] It is required to provide a frequency value for a user
#            created input clock port.
#
# The advice is addressed to whoever creates the port, and that is Vivado. The
# INFO lines after it show the rule creating sys_clock and setting FREQ_HZ to
# the board's 125 MHz. Creating the port here instead, with -freq_hz, would
# answer the warning and take the clock pin constraint away from the board file
# with it: constraints/pynq_z2_cva5.xdc deliberately does not constrain that
# pin, so it would have to grow a PACKAGE_PIN and a create_clock that the board
# file supplies today. Not worth it for a warning the tool raises about itself.
apply_bd_automation -rule xilinx.com:bd_rule:board \
  -config { Board_Interface {sys_clock ( System Clock ) } Manual_Source {Auto}} \
  [get_bd_pins clk_wiz_0/clk_in1]

# ---- One switch drives every reset, active low ----------------------------
# Created rather than externalised, so the polarity is stated once, on the
# port, and every consumer takes it from there. Switch down is reset asserted,
# switch up is run.
create_bd_port -dir I -type rst reset_sw
set_property CONFIG.POLARITY ACTIVE_LOW [get_bd_ports reset_sw]
connect_bd_net [get_bd_ports reset_sw] [get_bd_pins proc_sys_reset_0/ext_reset_in]
connect_bd_net [get_bd_ports reset_sw] [get_bd_pins clk_wiz_0/resetn]

connect_bd_net [get_bd_pins clk_wiz_0/clk_out1] [get_bd_pins proc_sys_reset_0/slowest_sync_clk]
connect_bd_net [get_bd_pins clk_wiz_0/locked]   [get_bd_pins proc_sys_reset_0/dcm_locked]

# ---- Clock and reset handles ----------------------------------------------
# One reset, the board switch, for the core and every peripheral. cva5_top's
# rstn is what holds the Debug Module out of reset, so nothing the debugger
# drives may reach this net. See the ndmreset note below.
set sys_clk  [get_bd_pins clk_wiz_0/clk_out1]
set sys_rstn [get_bd_pins proc_sys_reset_0/peripheral_aresetn]

connect_bd_net $sys_clk  [get_bd_pins cva5_uart_0/clk]
connect_bd_net $sys_rstn [get_bd_pins cva5_uart_0/rstn]

# ---- Processor ------------------------------------------------------------
create_bd_cell -type ip -vlnv xilinx.com:user:cva5_top:1.0 cva5_top_0
# 128 KB of main memory, preloaded from sw/ram.mif. The parameter is the bare
# name "ram.mif" because tdp_ram's $readmemh resolves it against the
# out-of-context synthesis run directory and nowhere else, which is why
# package_as_ip_pynq_z2.tcl puts the file inside the packaged IP.
set_property -dict [list CONFIG.WORDS {32768} CONFIG.LOCAL_MEM {ram.mif}] \
    [get_bd_cells cva5_top_0]
connect_bd_net $sys_clk  [get_bd_pins cva5_top_0/clk]
connect_bd_net $sys_rstn [get_bd_pins cva5_top_0/rstn]

# cva5_top/ndmreset is deliberately left unconnected, and the pin stays on the
# IP for whoever wants it.
#
# Driving the peripherals from it takes a second proc_sys_reset. One block
# cannot do it: proc_sys_reset asserts all of its outputs on mb_debug_sys_rst,
# so it would reset cva5_top too, and cva5_top's rstn is what holds the Debug
# Module out of reset, which means the debugger would be resetting itself and
# clearing the bit that asked for it.
#
# A second block is what this design had, and the Debug Module stopped
# answering DMI as soon as the PLIC joined that reset domain: dtmcs read
# correctly, every DMI access came back busy, and the core itself ran fine.
# Nothing in the timing, bus skew, CDC or packaging reports showed a cause.
# Putting the PLIC back on sys_rstn is what fixed it, and the mechanism is
# still unexplained. Upstream CVA5's own pynq_z2_sys.tcl has never had a
# second block, and its PLIC sits on sys_rstn.
#
# rtl/axi/cva5_plic_axi.sv's reset comment stated this rule before the block
# ever reached the board, and gives a mechanism: a debugger asserts ndmreset
# and then talks to the system bus, so an access to a peripheral held in reset
# never completes. That is a bus hang rather than the DMI one seen here, so it
# is a partial explanation at best, but the rule held.
#
# cva5_wrapper folds ndmreset into the CPU's own reset regardless, keeping it
# clear of the Debug Module and main memory, so 'monitor reset halt' still
# restarts the program. What it no longer does is reset the peripherals.

# ---- CLINT ----------------------------------------------------------------
# A peripheral on the bus, not something inside the CPU IP. Two nets go back to
# cva5_top and they are interrupts, not data: RISC-V gives the timer and
# software interrupts their own mip bits, MTIP at cause 7 and MSIP at cause 3,
# so they come from the CLINT directly.
#
# mtime's 64-bit count does not go back. It fed one CSR, time and timeh, and
# the core reports that CSR as unimplemented, so software reads the count where
# this peripheral publishes it, at CLINT_BASE + 0xBFF8. The port stays on the
# IP, unconnected, for a second hart or a wfi test that wants it.
#
# Reset by sys_rstn, the board switch alone, so mtime, mtimecmp and the pending
# bits survive a restart under gdb. A program that uses the timer writes its own
# deadline rather than trusting what the last run left behind.
create_bd_cell -type ip -vlnv xilinx.com:user:cva5_clint_axi:1.0 cva5_clint_0
connect_bd_net $sys_clk  [get_bd_pins cva5_clint_0/clk]
connect_bd_net $sys_rstn [get_bd_pins cva5_clint_0/rstn]
connect_bd_net [get_bd_pins cva5_clint_0/mtip] [get_bd_pins cva5_top_0/mtip]
connect_bd_net [get_bd_pins cva5_clint_0/msip] [get_bd_pins cva5_top_0/msip]

# ---- SPI --------------------------------------------------------------------
# pulp-platform's axi_spi_master, in place of axi_quad_spi. Four chip selects
# out to the Arduino shield header; constraints/pynq_z2_spi.xdc has the pins
# and the loopback jumper the software test uses.
#
# Ahead of the PLIC because its irq, end of transfer or a FIFO watermark ORed
# into one line, is source 2 on the concat below, and a block design cannot
# reference a cell that does not exist yet.
#
# Reset by sys_rstn like every other peripheral here. The rule and what
# breaking it cost are in rtl/axi/cva5_plic_axi.sv's reset comment and in the
# ndmreset note above.
if {$INCLUDE_SPI} {
    create_bd_cell -type ip -vlnv xilinx.com:user:cva5_spi_axi:1.0 cva5_spi_0
    connect_bd_net $sys_clk  [get_bd_pins cva5_spi_0/clk]
    connect_bd_net $sys_rstn [get_bd_pins cva5_spi_0/rstn]

    make_bd_pins_external -name spi_sck  [get_bd_pins cva5_spi_0/spi_sck]
    make_bd_pins_external -name spi_mosi [get_bd_pins cva5_spi_0/spi_mosi]
    make_bd_pins_external -name spi_miso [get_bd_pins cva5_spi_0/spi_miso]
    make_bd_pins_external -name spi_csn  [get_bd_pins cva5_spi_0/spi_csn]
}

# ---- I2C --------------------------------------------------------------------
# Alex Forencich's i2c_master_axil, in place of Xilinx's axi_iic. The only
# peripheral here whose slave port is already AXI4-Lite, so cva5_i2c_axi is a
# reset inversion, the open-drain triplets and a wider address port, nothing
# else.
#
# The IP carries no inout and resolves no tri-state. An inferred high-Z inside
# an IP does not survive that IP's own out-of-context synthesis run: Vivado
# converts the tricell to logic (Synth 8-5799), the line is driven high rather
# than released, and every slave ACK becomes invisible. cva5_i2c_axi.sv has the
# full account and the three other arrangements that would also work.
#
# So the pad is Vivado's. package_openhw_ips.tcl declares the triplets as an
# IIC bus interface, and exporting that whole interface, rather than making six
# scalar pins external, is what makes the wrapper generator instantiate the
# buffers. It only does that for an interface port that declares the _I/_O/_T
# group; three loose scalars get three ports and no buffer. The check under
# Finalise counts them.
#
# Open drain, so the bus needs external pull-ups, which the PYNQ-Z2 has on the
# Arduino header (R49/R50, 2.2k to 3V3 on AR_SCL/AR_SDA).
#
# No interrupt: this master has no irq output at all, so unlike the SPI there is
# nothing to add to cva5_irq_concat. It is polled through STATUS.
if {$INCLUDE_I2C} {
    create_bd_cell -type ip -vlnv xilinx.com:user:cva5_i2c_axi:1.0 cva5_i2c_0
    connect_bd_net $sys_clk  [get_bd_pins cva5_i2c_0/clk]
    connect_bd_net $sys_rstn [get_bd_pins cva5_i2c_0/rstn]

    # One interface port, not six pins. Fail loudly if the IP has no IIC
    # interface, because make_bd_intf_pins_external on an empty list is silent
    # and the design would come out with no I2C pins at all.
    set i2c_intf [get_bd_intf_pins -quiet cva5_i2c_0/IIC]
    if {[llength $i2c_intf] == 0} {
        error "cva5_i2c_0 has no IIC interface pin. The packager did not\
 create it: re-run package_openhw_ips.tcl and check for the \"declared IIC\
 interface\" line, and see the note in cva5_i2c_axi.sv."
    }
    make_bd_intf_pins_external -name i2c $i2c_intf
}

# ---- PLIC -------------------------------------------------------------------
# The platform interrupt controller, upstream CVA5's own vendored under a new
# name. Device interrupts arrive here and leave as the core's one external
# interrupt. The register map is the standard RISC-V one, so software written
# against QEMU's virt machine or a SiFive part works unchanged.
#
# NUM_SOURCES is 3 whatever this build contains. Source numbers are what
# software uses, so a build without the SPI must not renumber the accelerator
# and force sw/soc.h to change with the configuration. A source nothing drives
# is one that never fires, which costs a few LUTs and nothing else.
#
# EDGE_SENSITIVE stays 0 for every source, which is right even for the SPI's
# end-of-transfer pulse. cva5_plic_gateway latches: ip <= (ip | raise) &
# ~in_progress & ~claim, so one cycle high is enough and the pending bit stays
# up until it is claimed. Its edge path is irq ^ irq_r, which triggers on both
# edges, so a pulse would raise a second time as it fell. Sensitivity is a
# parameter rather than a port so that unused sources need nothing tied to
# them, which on a block design would mean a Xilinx constant.
#
# Reset by sys_rstn, the board switch alone, so the pending bits, the enables
# and the priorities survive a restart under gdb. A program puts the PLIC into
# a known state before trusting it.
if {$INCLUDE_PLIC} {
    create_bd_cell -type ip -vlnv xilinx.com:user:cva5_plic_axi:1.0 cva5_plic_0
    set_property -dict [list CONFIG.NUM_SOURCES {3}] [get_bd_cells cva5_plic_0]
    connect_bd_net $sys_clk  [get_bd_pins cva5_plic_0/clk]
    connect_bd_net $sys_rstn [get_bd_pins cva5_plic_0/rstn]

    # The sources, gathered into one vector, because a block design attaches a
    # net to a whole pin and cannot drive two bits of irq_srcs separately.
    # HAS_SRC2 and HAS_SRC3 zero the bits of the devices this build leaves
    # out; their pins are still parked on a real net, because an unconnected
    # input is a synthesis warning and this tree does not carry those. The
    # UART's interrupt is as good a net as any and says plainly that the pin
    # goes nowhere.
    create_bd_cell -type ip -vlnv xilinx.com:user:cva5_irq_concat:1.0 irq_concat_0
    set_property -dict [list CONFIG.HAS_SRC2 $INCLUDE_SPI \
                             CONFIG.HAS_SRC3 $INCLUDE_ACCEL] \
        [get_bd_cells irq_concat_0]
    connect_bd_net [get_bd_pins cva5_uart_0/irq] [get_bd_pins irq_concat_0/src1]
    connect_bd_net [get_bd_pins irq_concat_0/irq_srcs] \
                   [get_bd_pins cva5_plic_0/irq_srcs]
    if {$INCLUDE_SPI} {
        connect_bd_net [get_bd_pins cva5_spi_0/irq] [get_bd_pins irq_concat_0/src2]
    } else {
        connect_bd_net [get_bd_pins cva5_uart_0/irq] [get_bd_pins irq_concat_0/src2]
    }
    if {!$INCLUDE_ACCEL} { connect_bd_net [get_bd_pins cva5_uart_0/irq] [get_bd_pins irq_concat_0/src3] }
}

# ---- The core's other two inputs ------------------------------------------
# external is MEIP, and what drives it depends on whether this build has a
# PLIC. With one, every device interrupt is collected there and eip is the
# single line into the core. Without one there is nothing to aggregate, so the
# UART's interrupt goes straight in.
#
# The UART's irq has no enable behind it: lowRISC's core drives it from
# !rx_fifo_empty, so it is asserted whenever an unread byte is waiting. With a
# console attached that means it is often high. Nothing reaches the core until
# software sets mie.MEIE, and the PLIC's enable and threshold gate it too, but
# the line itself is not quiet by default.
if {$INCLUDE_PLIC} {
    connect_bd_net [get_bd_pins cva5_plic_0/eip] [get_bd_pins cva5_top_0/external]
} else {
    connect_bd_net [get_bd_pins cva5_uart_0/irq] [get_bd_pins cva5_top_0/external]
}

# cpu_halt is active high and held low. It existed so a host processor could
# hold the core while it wrote main memory; there is none here, and the debug
# module's haltreq does that job over JTAG. xlconstant is a Xilinx IP, but it
# is a literal rather than logic, in the same class as clk_wiz and
# proc_sys_reset: there is nothing to replace it with.
create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_zero
set_property -dict [list CONFIG.CONST_WIDTH {1} CONFIG.CONST_VAL {0}] \
    [get_bd_cells const_zero]
connect_bd_net [get_bd_pins const_zero/dout] [get_bd_pins cva5_top_0/cpu_halt]

# Left unconnected on purpose: cva5_top's two AXI slave ports into main memory,
# s_axi_ext and s_axi_acc. Those carried a host processor and an accelerator's
# DMA in the design this came from, and that design built with s_axi_acc
# unconnected whenever the accelerator was absent, which is the normal case.
# Loading a program is JTAG's job here.

# ---- Peripheral interconnect ----------------------------------------------
# One AXI4-Lite crossbar. Two slave ports, the CPU's peripheral bus and the
# debug module's system bus access, and one master port per peripheral. Nothing
# on this bus bursts: main memory is answered inside cva5_top and the
# peripherals are registers.
#
# The IP has six master ports, one per peripheral the address map reserves a
# window for, and this build fills only the ones soc_config.tcl asks for.
create_bd_cell -type ip -vlnv xilinx.com:user:cva5_axi_xbar:1.0 axi_xbar_0
connect_bd_net $sys_clk  [get_bd_pins axi_xbar_0/clk]
connect_bd_net $sys_rstn [get_bd_pins axi_xbar_0/rstn]

# Close the window of every peripheral this build leaves out.
#
# The crossbar decodes all six windows from its own parameters, and a master
# port with nothing on the end of it never returns ready. Without this, an
# access to an absent peripheral's address stalls the bus and the core hangs
# with no indication of why. Setting a window's size to zero drops its rule,
# so the Lite crossbar's own error slave answers instead and the core takes an
# access fault, which a debugger can see.
#
# The value is read back rather than trusted. If the packager did not expose
# the parameter the write would do nothing, the window would stay open, and
# the only symptom would be a hang months from now.
proc cva5_close_window {cell param} {
    set_property CONFIG.$param 0 [get_bd_cells $cell]
    set v [string trim [get_property CONFIG.$param [get_bd_cells $cell]]]
    set ok 0
    if {[regexp {([0-9a-fA-F]+)$} $v -> digits]} {
        if {[scan $digits %x] == 0} { set ok 1 }
    }
    if {!$ok} {
        error "could not close $cell's $param: it reads back as '$v'. An\
 access to that peripheral's address would stall the bus."
    }
    puts "pynq_z2_sys: $param closed"
}

if {!$INCLUDE_PLIC}  { cva5_close_window axi_xbar_0 PLIC_SIZE }
if {!$INCLUDE_SPI}   { cva5_close_window axi_xbar_0 SPI_SIZE }
if {!$INCLUDE_I2C}   { cva5_close_window axi_xbar_0 I2C_SIZE }
if {!$INCLUDE_ACCEL} { cva5_close_window axi_xbar_0 ACCEL_SIZE }

connect_bd_intf_net [get_bd_intf_pins cva5_top_0/m_axi]     [get_bd_intf_pins axi_xbar_0/s_axi_cpu]
connect_bd_intf_net [get_bd_intf_pins cva5_top_0/m_axi_dbg] [get_bd_intf_pins axi_xbar_0/s_axi_dbg]

connect_bd_intf_net [get_bd_intf_pins axi_xbar_0/m_axi_uart]  [get_bd_intf_pins cva5_uart_0/s_axi]
connect_bd_intf_net [get_bd_intf_pins axi_xbar_0/m_axi_clint] [get_bd_intf_pins cva5_clint_0/s_axi]
if {$INCLUDE_PLIC} {
    connect_bd_intf_net [get_bd_intf_pins axi_xbar_0/m_axi_plic] \
                        [get_bd_intf_pins cva5_plic_0/s_axi]
}
if {$INCLUDE_SPI} {
    connect_bd_intf_net [get_bd_intf_pins axi_xbar_0/m_axi_spi] \
                        [get_bd_intf_pins cva5_spi_0/s_axi]
}
if {$INCLUDE_I2C} {
    connect_bd_intf_net [get_bd_intf_pins axi_xbar_0/m_axi_i2c] \
                        [get_bd_intf_pins cva5_i2c_0/s_axi]
}

# ---- Address map ----------------------------------------------------------
# Every link here is point to point, so nothing in the block design decodes an
# address. The crossbar decodes from its own parameters, whose defaults are
# sw/soc.h's numbers, so sw/soc.h stays the single source of truth. The
# segments below exist so the address editor describes what the hardware does.
assign_bd_address

# The segment's name is derived per master space and changes with the Vivado
# version and with whether the slave cell has more than one interface, so try
# the spellings rather than naming one.
proc cva5_seg {args} {
    foreach p $args {
        set s [get_bd_addr_segs -quiet $p]
        if {$s ne ""} { return $s }
    }
    return ""
}

# 4K, the aperture cva5_uart's 12-bit address port gives it. A wider range is
# refused, because a segment cannot be larger than the slave's address block.
# The crossbar decodes a 64 KB window to this port and the UART aliases within
# it, exactly as axi_uartlite's four registers did.
set uart_seg [cva5_seg {axi_xbar_0/m_axi_uart/SEG_cva5_uart_0_reg0} \
                       {axi_xbar_0/m_axi_uart/SEG_cva5_uart_0_Reg} \
                       {axi_xbar_0/m_axi_uart/SEG_cva5_uart_0_s_axi}]
if {$uart_seg eq ""} { error "the crossbar's UART port has no address segment" }
set_property offset 0x10000000 $uart_seg
set_property range  4K         $uart_seg

# 64K, matching cva5_clint_axi's 16-bit slave address port.
set clint_seg [cva5_seg {axi_xbar_0/m_axi_clint/SEG_cva5_clint_0_reg0} \
                        {axi_xbar_0/m_axi_clint/SEG_cva5_clint_0_Reg} \
                        {axi_xbar_0/m_axi_clint/SEG_cva5_clint_0_s_axi}]
if {$clint_seg eq ""} { error "the crossbar's CLINT port has no address segment" }
set_property offset 0x02000000 $clint_seg
set_property range  64K        $clint_seg

# 64M, matching cva5_plic_axi's 26-bit slave address port and the window
# sw/soc.h reserves. The standard PLIC map needs up to 0x200004, so anything
# from 4M up would do; 64M is what the device decodes and what CVA6 reserves,
# and a segment cannot exceed the slave's own block in any case.
if {$INCLUDE_PLIC} {
    set plic_seg [cva5_seg {axi_xbar_0/m_axi_plic/SEG_cva5_plic_0_reg0} \
                           {axi_xbar_0/m_axi_plic/SEG_cva5_plic_0_Reg} \
                           {axi_xbar_0/m_axi_plic/SEG_cva5_plic_0_s_axi}]
    if {$plic_seg eq ""} { error "the crossbar's PLIC port has no address segment" }
    set_property offset 0x0C000000 $plic_seg
    set_property range  64M        $plic_seg
}

# 4K, the floor a Vivado address segment can be given and what cva5_spi_axi's
# 12-bit slave port offers. The device decodes 128 bytes and aliases within the
# window; the crossbar decodes the full 8 MB sw/soc.h reserves to this port.
if {$INCLUDE_SPI} {
    set spi_seg [cva5_seg {axi_xbar_0/m_axi_spi/SEG_cva5_spi_0_reg0} \
                          {axi_xbar_0/m_axi_spi/SEG_cva5_spi_0_Reg} \
                          {axi_xbar_0/m_axi_spi/SEG_cva5_spi_0_s_axi}]
    if {$spi_seg eq ""} { error "the crossbar's SPI port has no address segment" }
    set_property offset 0x20000000 $spi_seg
    set_property range  4K         $spi_seg
}

# 4K, which is both what cva5_i2c_axi's 12-bit slave port offers and the whole
# window the crossbar decodes to this port. The I2C is the one peripheral whose
# segment and window are the same size.
if {$INCLUDE_I2C} {
    set i2c_seg [cva5_seg {axi_xbar_0/m_axi_i2c/SEG_cva5_i2c_0_reg0} \
                          {axi_xbar_0/m_axi_i2c/SEG_cva5_i2c_0_Reg} \
                          {axi_xbar_0/m_axi_i2c/SEG_cva5_i2c_0_s_axi}]
    if {$i2c_seg eq ""} { error "the crossbar's I2C port has no address segment" }
    set_property offset 0x28000000 $i2c_seg
    set_property range  4K         $i2c_seg
}

# ---- Finalise -------------------------------------------------------------
regenerate_bd_layout
validate_bd_design

make_wrapper -files [get_files ./vivado/CVA5BD/CVA5BD.srcs/sources_1/bd/soc/soc.bd] -top
set soc_wrapper ./vivado/CVA5BD/CVA5BD.gen/sources_1/bd/soc/hdl/soc_wrapper.v
add_files $soc_wrapper
update_compile_order -fileset sources_1

# ---- The I2C pad, checked ---------------------------------------------------
#
# Nothing in this repository holds the I2C tri-state; the IIC interface is
# exported above and the wrapper generator is what instantiates the buffers.
# This is the one place that can be confirmed, and unlike an inferred
# tri-state, which only becomes a buffer during synthesis and never appears in
# a file, a declared interface puts the IOBUFs here textually. So counting them
# is meaningful, and an empty count means the pad is missing rather than merely
# invisible.
#
# Worth having because the failure is silent downstream: no buffers means the
# lines are driven instead of released, and the first symptom is an I2C scan
# that finds nothing, which is also what an empty bus looks like.
if {$INCLUDE_I2C} {
    set fh [open $soc_wrapper r]
    set wrapper_rtl [read $fh]
    close $fh

    set n_iobuf [regexp -all {\mIOBUF\M} $wrapper_rtl]
    if {$n_iobuf < 2} {
        error "soc_wrapper.v has $n_iobuf IOBUF instances, expected at least 2\
 (scl and sda). The IIC interface did not produce a pad. Check the packaging\
 log for the \"declared IIC interface\" line, and see the note in\
 cva5_i2c_axi.sv."
    }

    # And report the inout names the wrapper actually created, because the XDC
    # has to constrain those exact names and Vivado derives them from the
    # interface port rather than from anything written here. A mismatch is an
    # XDC error on a missing port, which is a fine way to fail, but knowing the
    # real names beforehand is cheaper than reading that error.
    set wrapper_inouts {}
    foreach line [split $wrapper_rtl "\n"] {
        if {[regexp {^\s*inout\s+(?:wire\s+)?(\w+)} $line -> nm]} {
            lappend wrapper_inouts $nm
        }
    }
    puts "pynq_z2_sys: $n_iobuf IOBUF instances in soc_wrapper.v"
    puts "pynq_z2_sys: wrapper inout ports: $wrapper_inouts"

    foreach want {i2c_scl_io i2c_sda_io} {
        if {[lsearch -exact $wrapper_inouts $want] < 0} {
            error "constraints/pynq_z2_i2c.xdc constrains $want, which the\
 wrapper does not have. Its inouts are: $wrapper_inouts. Rename the two I2C\
 constraints to match, or rename the interface port above."
        }
    }
}

# ---- Constraints ----------------------------------------------------------
add_files -fileset constrs_1 -norecurse ./constraints/pynq_z2_cva5.xdc

# The SPI's pins, only when this build has them: get_ports on a port that does
# not exist fails the run, so these cannot sit in the always-added file.
if {$INCLUDE_SPI} {
    add_files -fileset constrs_1 -norecurse ./constraints/pynq_z2_spi.xdc
}
if {$INCLUDE_I2C} {
    add_files -fileset constrs_1 -norecurse ./constraints/pynq_z2_i2c.xdc
}

# The JTAG clock, its clock-domain crossing and the waiver for the methodology
# check they provoke are implementation only. They all name cells inside
# cva5_top, a packaged IP synthesised out of context: during top-level
# synthesis that hierarchy is a black box, so every query inside it returns
# nothing and the constraints fail with "No valid object(s) found" even though
# the implementation run resolves them fine. And a waiver created in an
# interactive session does nothing for a run, so it has to be in the build.
add_files -fileset constrs_1 -norecurse ./constraints/pynq_z2_jtag.xdc
set_property USED_IN {implementation} \
    [get_files ./constraints/pynq_z2_jtag.xdc]

close_project
