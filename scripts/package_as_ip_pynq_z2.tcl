# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#
# Package CVA5, its debug subsystem and its local memory as a Vivado IP.
#
#   vivado -mode batch -source scripts/package_as_ip_pynq_z2.tcl
#
# Output: ./vivado/ip_repo

source ./scripts/ip_metadata.tcl

create_project -force -part xc7z020clg400-1 CVA5IP ./vivado/CVA5IP

# The core goes in whole: every file under it is reached from cva5_top.
add_files -force {components/cva5/core}

# Listed file by file rather than adding rtl/ recursively. The peripheral IPs
# live there too, cva5_top instantiates none of them, and the packager warns
# once per unreferenced file. They are packaged by package_openhw_ips.tcl.
add_files -norecurse {
    rtl/vendor/boot_rom.sv
    rtl/debug/vendor/cdc_2phase_clearable.sv
    rtl/debug/dm_sba_axil.sv
    rtl/debug/dm_mem_port.sv
    rtl/debug/cva5_ram_port.sv
    rtl/debug/cva5_ram_mux.sv
    rtl/debug/cva5_sba_split.sv
    rtl/debug/cva5_debug_subsys.sv
    rtl/cva5_wrapper.sv
    rtl/cva5_top.v
}

# riscv-dbg v0.10.1, common_cells v1.24.0. Listed explicitly because riscv-dbg
# ships two DMI tap variants and only the BSCANE2 one is used here.
add_files -norecurse {
    third_party/common_cells/src/cdc_reset_ctrlr_pkg.sv
    third_party/common_cells/src/sync.sv
    third_party/common_cells/src/spill_register_flushable.sv
    third_party/common_cells/src/spill_register.sv
    third_party/common_cells/src/cdc_4phase.sv
    third_party/common_cells/src/cdc_reset_ctrlr.sv
    third_party/common_cells/src/fifo_v3.sv
    third_party/common_cells/src/deprecated/fifo_v2.sv
    third_party/riscv-dbg/src/dm_pkg.sv
    third_party/riscv-dbg/debug_rom/debug_rom.sv
    third_party/riscv-dbg/debug_rom/debug_rom_one_scratch.sv
    third_party/riscv-dbg/src/dm_csrs.sv
    third_party/riscv-dbg/src/dm_mem.sv
    third_party/riscv-dbg/src/dmi_cdc.sv
    third_party/riscv-dbg/src/dmi_bscane_tap.sv
    third_party/riscv-dbg/src/dm_sba.sv
    third_party/riscv-dbg/src/dm_top.sv
    third_party/riscv-dbg/src/dmi_jtag.sv
}

# tdp_ram preloads from cva5_top's LOCAL_MEM, the bare name "ram.mif", which an
# out-of-context synthesis run resolves only against its own directory. So the
# image must be inside the IP, and a missing one must stop the build: without
# it synthesis emits a zeroed memory, and a core executing zeros looks exactly
# like the parked core the real image produces.
if {![file exists sw/ram.mif]} {
    error "sw/ram.mif is missing: run 'make -C sw ram' first"
}
add_files -norecurse {sw/ram.mif}

set_property top cva5_top [current_fileset]
update_compile_order -fileset sources_1

ipx::package_project -root_dir ./vivado/ip_repo -vendor xilinx.com \
    -library user -taxonomy /UserIP -import_files -set_current false -force
ipx::unload_core ./vivado/ip_repo/component.xml
ipx::edit_ip_in_project -upgrade true -name tmp_edit_project \
    -directory ./vivado/ip_repo ./vivado/ip_repo/component.xml
ipx::update_source_project_archive -component [ipx::current_core]

# Vivado associates only the first inferred interface with the clock, so the
# others must say which clock drives them or they report no clock domain and
# the block design cannot check propagation.
foreach busif {m_axi_dbg s_axi_ext s_axi_acc} {
    ipx::associate_bus_interfaces -busif $busif -clock clk [ipx::current_core]
}

set desc "CVA5 RV32IM soft processor: the core, its JTAG debug module and its"
append desc " local memory, an AXI4-Lite master for peripherals, a second for"
append desc " the debugger's system bus, and two AXI4 slaves into main memory."
cva5_ip_metadata $desc 100000000

ipx::create_xgui_files [ipx::current_core]
ipx::update_checksums [ipx::current_core]
ipx::check_integrity [ipx::current_core]
ipx::save_core [ipx::current_core]
ipx::move_temp_component_back -component [ipx::current_core]
close_project -delete
close_project
