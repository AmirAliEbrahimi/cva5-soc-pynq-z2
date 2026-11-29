# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#
# Metadata both packaging scripts apply to the IP currently open for editing.
#
#   source ./scripts/ip_metadata.tcl
#   cva5_ip_metadata "what this block is" 100000000
#
# Call it between ipx::edit_ip_in_project and ipx::update_checksums, the window
# where [ipx::current_core] exists and is writable.

proc cva5_ip_metadata {description {freq_hz 0}} {
    set core [ipx::current_core]

    # ipx::package_project seeds the description from the module name, which
    # IP_Flow 19-11888 rejects as not meaningful. It has to differ from both the
    # name and the display name, so the display name keeps the module name and
    # this carries the sentence.
    set_property description $description $core

    if {$freq_hz <= 0} {
        return
    }

    # IP_Flow 19-11770 wants a FREQ_HZ on the clock interface. Nothing here
    # reads it: the UART's baud divisor and the CLINT's prescaler are module
    # parameters. So it is a declaration with a default, and value_resolve_type
    # user lets the block design propagate the real frequency into it instead of
    # reporting a mismatch.
    set clk_if [ipx::get_bus_interfaces clk -of_objects $core]
    if {[llength $clk_if] == 0} {
        error "cva5_ip_metadata: no clock interface named clk on this core"
    }

    # Listed rather than queried by name: on a freshly packaged core FREQ_HZ
    # does not exist yet, and a name query matching nothing is itself a warning.
    set have_freq 0
    foreach p [ipx::get_bus_parameters -of_objects $clk_if] {
        if {[get_property name $p] eq "FREQ_HZ"} { set have_freq 1 }
    }
    if {!$have_freq} {
        ipx::add_bus_parameter FREQ_HZ $clk_if
    }

    set freq [ipx::get_bus_parameters FREQ_HZ -of_objects $clk_if]
    set_property value $freq_hz $freq
    set_property value_resolve_type user $freq
}
