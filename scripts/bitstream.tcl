# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#==============================================================================
# Synthesis, implementation and the bitstream.
#
# Run by tools/build-bitstream.sh, after scripts/pynq_z2_sys.tcl has created
# the project. The parallel job count arrives as the one tclarg.
#
# No implementation strategy is set here, on purpose. The default strategy
# closes timing on this design at 100 MHz, and a design that needs a tuned
# strategy to close timing has a problem that belongs in the RTL or the
# constraints rather than hidden in a build script.
#==============================================================================

set jobs 4
if {[llength $argv] >= 1} {
    set jobs [lindex $argv 0]
}

open_project ./vivado/CVA5BD/CVA5BD.xpr

# ---- Synthesis ------------------------------------------------------------
launch_runs synth_1 -jobs $jobs
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
    error "synthesis failed. See build/bitstream.log and\
 [get_property DIRECTORY [get_runs synth_1]]"
}

# ---- Implementation and the bitstream -------------------------------------
# write_bitstream runs the bitstream DRCs, which is where an unconstrained or
# wrongly named top-level port shows up. The three ports this design has are
# reset_sw, uart_tx and uart_rx, and constraints/pynq_z2_cva5.xdc names exactly
# those; JTAG needs none, because the debug module reaches the host through the
# FPGA's own BSCANE2 tap.
launch_runs impl_1 -to_step write_bitstream -jobs $jobs
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    error "implementation failed. See build/bitstream.log and\
 [get_property DIRECTORY [get_runs impl_1]]"
}

# ---- Reports --------------------------------------------------------------
open_run impl_1
report_timing_summary -max_paths 10 -file ./build/timing.rpt
report_utilization    -file ./build/utilization.rpt

# Vivado asks for this by name whenever set_bus_skew is in the design:
#
#   WARNING: [Timing 38-436] There are set_bus_skew constraint(s) in this
#            design. Please run report_bus_skew to ensure that bus skew
#            requirements are met.
#
# It is right to ask. set_bus_skew is not a timing exception, so the clock
# group in constraints/pynq_z2_jtag.xdc does not cover it and the timing
# summary above does not report it. This is the only check on the payload bound
# across the debug module's clock-domain crossing.
report_bus_skew -file ./build/bus_skew.rpt

set wns [get_property STATS.WNS [get_runs impl_1]]
set whs [get_property STATS.WHS [get_runs impl_1]]
puts [format "pynq_z2: setup slack %s ns, hold slack %s ns" $wns $whs]

# ---- The bitstream --------------------------------------------------------
# Copied to a stable path, because the run directory's name follows the
# wrapper's and the load flow should not have to know it.
set bit [glob -nocomplain ./vivado/CVA5BD/CVA5BD.runs/impl_1/*.bit]
if {[llength $bit] != 1} {
    error "expected one .bit in the implementation run, found: $bit"
}
file copy -force [lindex $bit 0] ./build/soc.bit
puts "pynq_z2: bitstream at build/soc.bit"

close_project

# Timing is checked last, so the bitstream and both reports are in place
# whatever the answer. A bitstream that misses timing is still worth loading to
# see how it misbehaves, and the reports say where to look.
if {$wns < 0 || $whs < 0} {
    error "timing not met: setup slack $wns ns, hold slack $whs ns.\
 See build/timing.rpt."
}
