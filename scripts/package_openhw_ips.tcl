# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#==============================================================================
# Package the open-hardware AXI blocks as Vivado IP.
#
#   vivado -mode batch -source scripts/package_openhw_ips.tcl
#
# Run from the repository root, before pynq_z2_sys.tcl. Each IP lands in its own
# directory under ./vivado/ip_repo_openhw, which pynq_z2_sys.tcl adds to the
# project's IP repository paths alongside ./vivado/ip_repo, the CVA5 core IP
# packaged by package_as_ip_pynq_z2.tcl.
#
# Needs the submodules:  git submodule update --init
#==============================================================================

# Sourced twice in one interactive Vivado session, `dict set` would add to
# whatever these already held, and an IP removed from this file would go on
# being packaged from the stale copy in memory. Start from nothing.
unset -nocomplain openhw_ips openhw_busifs openhw_descs openhw_clockless

set openhw_repo ./vivado/ip_repo_openhw

# Shared with package_as_ip_pynq_z2.tcl. Defines cva5_ip_metadata, and its
# header records the packager's warnings: the two it answers and the two
# nothing here can.
source ./scripts/ip_metadata.tcl

# The self-contained copies of pulp's AXI4-Lite sources are build products, not
# committed, so regenerate them here rather than trusting whatever is on disk.
puts "==> regenerating rtl/vendor from third_party/axi"
exec python3 tools/vendor-pulp-sv.py >@stdout 2>@stderr

# Each entry: IP name -> source files in compile order, packages and leaf
# modules first, the wrapper last. Vivado is told the top module explicitly
# below and does its own dependency analysis.
#
# A stale entry is reported as IP_Flow 19-3833, an unreferenced file not
# packaged, and that warning is the only check on these lists. Worth keeping
# the log clean enough that one line stands out.
#
# Only one IP here may carry axi_pkg, or two packaged IPs in one block design
# would both define it. The crossbar needs it, since axi_lite_xbar's
# configuration struct is an axi_pkg type, which is why the AXI4-Lite fan-out
# lives inside it rather than in an IP of its own.
dict set openhw_ips cva5_axi_xbar {
    third_party/axi/src/axi_pkg.sv
    third_party/common_cells/src/cf_math_pkg.sv
    third_party/common_cells/src/lzc.sv
    third_party/common_cells/src/counter.sv
    third_party/common_cells/src/delta_counter.sv
    third_party/common_cells/src/rr_arb_tree.sv
    third_party/common_cells/src/addr_decode.sv
    third_party/common_cells/src/fifo_v3.sv
    third_party/common_cells/src/spill_register_flushable.sv
    third_party/common_cells/src/spill_register.sv
    third_party/axi/src/axi_err_slv.sv
    rtl/vendor/axi_lite_to_axi.sv
    rtl/vendor/axi_lite_demux.sv
    rtl/vendor/axi_lite_mux.sv
    rtl/vendor/axi_lite_xbar.sv
    rtl/axi/cva5_axi_xbar.sv
}

# lowRISC's UART, replacing Xilinx's axi_uartlite and keeping its register map.
# The note at the top of rtl/vendor/uart.sv has the divergences from lowRISC.
#
# fifo_v3 appears here and in cva5_axi_xbar, the only module two packaged IPs in
# one block design share. The axi_pkg hazard above is specific to packages,
# which are compilation-unit scoped; identical copies of a module are not the
# same problem. If synthesis does complain that fifo_v3 is declared more than
# once, the fix is a renamed vendored copy for this IP, not a change to the UART.
dict set openhw_ips cva5_uart {
    third_party/common_cells/src/fifo_v3.sv
    rtl/vendor/uart.sv
    rtl/axi/cva5_uart.sv
}

# The CLINT, as a peripheral rather than something inside the CPU IP. mtime,
# mtip and msip leave as plain nets and land on cva5_top's interrupt inputs.
dict set openhw_ips cva5_clint_axi {
    rtl/vendor/cva5_clint.sv
    rtl/vendor/cva5_clint_wrapper.sv
    rtl/axi/cva5_clint_axi.sv
}

# Upstream CVA5's own PLIC, vendored under a new name: the platform interrupt
# controller, aggregating device interrupts into the core's single external
# interrupt. The register map is the standard RISC-V one, so software written
# against QEMU's virt machine or a SiFive part works unchanged.
#
# Compile order matters: the gateway and the comparison tree are instantiated
# by cva5_plic, which cva5_plic_wrapper instantiates in turn.
#
# Verilator reports a latch on next_state in cva5_plic_wrapper's AXI state
# machine. It is not one. The unique case covers all five enum values and the
# enum is three bits wide, so three encodings have no arm; `unique` tells
# synthesis the listed items are exhaustive and Vivado treats the rest as
# don't-care. The files are vendored unchanged apart from the rename, so the
# warning stays rather than a default arm that diverges from upstream. If a
# synthesis log ever does report a latch here, that reasoning was wrong.
dict set openhw_ips cva5_plic_axi {
    rtl/vendor/cva5_plic_gateway.sv
    rtl/vendor/cva5_plic_cmptree.sv
    rtl/vendor/cva5_plic.sv
    rtl/vendor/cva5_plic_wrapper.sv
    rtl/axi/cva5_plic_axi.sv
}

# Scalar interrupt lines into the vector the PLIC takes, because a block design
# cannot attach two nets to two bits of one pin. Ours rather than xlconcat,
# which is a Xilinx IP. No clock, no bus, one assignment.
dict set openhw_ips cva5_irq_concat {
    rtl/axi/cva5_irq_concat.sv
}

# pulp-platform's SPI master, replacing Xilinx's axi_quad_spi. Listed from the
# submodule rather than vendored, because no name here collides with it; the
# note at the top of rtl/axi/cva5_spi_axi.sv has the rest.
#
# Compile order is upstream's src_files.yml order, leaves before the top, which
# is the convention the entries above follow.
#
# axi_spi_master.sv, spi_master_axi_if.sv and spi_master_fifo.sv each define a
# `log2 macro, and the three definitions are byte-identical. Macros are
# compilation-unit scoped like packages, so a tool may report a redefinition;
# Verilator does not, and whether Vivado does has not been checked. If it does,
# the warning is benign, because nothing depends on which of three identical
# definitions wins. The files are listed unchanged either way, so the submodule
# can move without a merge.
dict set openhw_ips cva5_spi_axi {
    third_party/axi_spi_master/spi_master_clkgen.sv
    third_party/axi_spi_master/spi_master_rx.sv
    third_party/axi_spi_master/spi_master_tx.sv
    third_party/axi_spi_master/spi_master_fifo.sv
    third_party/axi_spi_master/spi_master_controller.sv
    third_party/axi_spi_master/spi_master_axi_if.sv
    third_party/axi_spi_master/axi_spi_master.sv
    rtl/axi/cva5_spi_axi.sv
}

# Alex Forencich's I2C master, in place of Xilinx's axi_iic, and the only
# peripheral here whose slave port is already AXI4-Lite. MIT, which is the one
# place this tree departs from Apache or Solderpad: more permissive than both,
# but with no explicit patent grant. The submodule is deprecated upstream and
# pinned at its final commit; rtl/axi/cva5_i2c_axi.sv's header says why it is
# still the best of the options.
dict set openhw_ips cva5_i2c_axi {
    third_party/verilog-i2c/rtl/axis_fifo.v
    third_party/verilog-i2c/rtl/i2c_master.v
    third_party/verilog-i2c/rtl/i2c_master_axil.v
    rtl/axi/cva5_i2c_axi.sv
}

# AXI interfaces Vivado infers from the port names, to be bound to the clock.
# The crossbar's SPI master port is listed because the port exists on the IP
# even though nothing is on it until INCLUDE_SPI is set.
dict set openhw_busifs cva5_axi_xbar {s_axi_cpu s_axi_dbg m_axi_uart m_axi_clint m_axi_plic m_axi_spi m_axi_i2c}
dict set openhw_busifs cva5_uart {s_axi}
dict set openhw_busifs cva5_clint_axi {s_axi}
dict set openhw_busifs cva5_plic_axi {s_axi}
dict set openhw_busifs cva5_irq_concat {}
dict set openhw_busifs cva5_spi_axi {s_axi}
dict set openhw_busifs cva5_i2c_axi {s_axi}

# One sentence per IP for the Vivado catalog, which is also what answers
# IP_Flow 19-11888. Say what the block is and where it came from; the file
# lists above carry the reasoning.
dict set openhw_descs cva5_axi_xbar {AXI4-Lite crossbar (pulp-platform axi_lite_xbar) with the address decode built in from sw/soc.h, in place of the Xilinx AXI Interconnect}
dict set openhw_descs cva5_uart {UART (lowRISC) behind an AXI4-Lite adapter, keeping axi_uartlite's register map}
dict set openhw_descs cva5_clint_axi {RISC-V core-local interruptor: mtime, mtimecmp and msip, driving the hart's timer and software interrupts directly}
dict set openhw_descs cva5_plic_axi {RISC-V platform-level interrupt controller, aggregating device interrupts into the hart's single external interrupt}
dict set openhw_descs cva5_irq_concat {Device interrupt lines into one vector for cva5_plic_axi, in place of xlconcat; HAS_SRC3 holds the third low when there is no accelerator}
dict set openhw_descs cva5_spi_axi {SPI master (pulp-platform axi_spi_master) in place of axi_quad_spi: four chip selects, a programmable clock divider and 32-bit TX and RX FIFOs}
dict set openhw_descs cva5_i2c_axi {I2C master (Alex Forencich verilog-i2c) with command, write and read FIFOs and a runtime prescaler, on open-drain pins}

# IPs with no clk port, so nothing for cva5_ip_metadata to put a FREQ_HZ on.
set openhw_clockless {cva5_irq_concat}

foreach ip [dict keys $openhw_ips] {
    set files [dict get $openhw_ips $ip]
    set out   $openhw_repo/$ip

    foreach f $files {
        if {![file exists $f]} {
            error "$ip: missing $f -- run 'git submodule update --init'"
        }
    }

    puts "==> packaging $ip"
    create_project -force -part xc7z020clg400-1 ${ip}_pkg ./vivado/${ip}_pkg
    add_files -norecurse $files
    set_property top $ip [current_fileset]
    update_compile_order -fileset sources_1

    ipx::package_project -root_dir $out -vendor xilinx.com -library user \
        -taxonomy /UserIP -import_files -set_current false -force
    ipx::unload_core $out/component.xml
    ipx::edit_ip_in_project -upgrade true -name ${ip}_edit -directory $out \
        $out/component.xml
    ipx::update_source_project_archive -component [ipx::current_core]

    # Vivado infers the AXI interfaces from the port names but not which clock
    # drives them. The block design wires clk and rstn by hand, so this is only
    # so the interfaces report a clock domain.
    foreach busif [dict get $openhw_busifs $ip] {
        ipx::associate_bus_interfaces -busif $busif -clock clk [ipx::current_core]
    }

    # The I2C's open-drain pins, as an IIC interface rather than six loose
    # ports, which is what gets the pad built for us.
    #
    # cva5_i2c_axi exposes scl_i/scl_o/scl_t and sda_i/sda_o/sda_t and resolves
    # no tri-state, because an inferred high-Z inside an IP does not survive
    # that IP's out-of-context synthesis run (Synth 8-5799; cva5_i2c_axi.sv has
    # the account). Vivado's block-design wrapper will instantiate the buffers
    # instead, but only for an *interface* port that declares the _I/_O/_T
    # triplet, not for three unrelated scalars made external.
    #
    # The declaration has to be explicit. Vivado does not infer this interface
    # from the port names, however they are spelled: packaging this core
    # reports s_axi, rstn and clk and nothing else. axi_iic does not rely on
    # inference either, declaring its IIC interface in its component.xml,
    # which is what this is the equivalent of.
    if {$ip eq "cva5_i2c_axi"} {
        set core [ipx::current_core]
        ipx::add_bus_interface IIC $core
        set iic [ipx::get_bus_interfaces IIC -of_objects $core]
        if {[llength $iic] == 0} {
            error "$ip: ipx::add_bus_interface IIC produced no interface"
        }
        set_property bus_type_vlnv        xilinx.com:interface:iic:1.0     $iic
        set_property abstraction_type_vlnv xilinx.com:interface:iic_rtl:1.0 $iic
        set_property interface_mode       master                           $iic

        # Logical name in the iic_rtl abstraction -> physical port here. A
        # wrong logical name fails on the set_property rather than silently
        # producing a partial interface, which is the failure mode worth
        # having: a half-mapped interface would export and then come out of
        # the wrapper without buffers.
        foreach {logical physical} {SCL_I scl_i SCL_O scl_o SCL_T scl_t
                                    SDA_I sda_i SDA_O sda_o SDA_T sda_t} {
            ipx::add_port_map $logical $iic
            set pm [ipx::get_port_maps $logical -of_objects $iic]
            if {[llength $pm] == 0} {
                error "$ip: no port map $logical on the IIC interface"
            }
            set_property physical_name $physical $pm
        }
        puts "==> $ip: declared IIC interface with\
[llength [ipx::get_port_maps -of_objects $iic]] port maps"
    }

    set clk_hz 100000000
    if {[lsearch -exact $openhw_clockless $ip] >= 0} {
        set clk_hz 0
    }
    cva5_ip_metadata [dict get $openhw_descs $ip] $clk_hz

    ipx::create_xgui_files [ipx::current_core]
    ipx::update_checksums [ipx::current_core]
    ipx::check_integrity [ipx::current_core]
    ipx::save_core [ipx::current_core]
    ipx::move_temp_component_back -component [ipx::current_core]
    close_project -delete
    close_project
    puts "==> $ip packaged in $out"
}
