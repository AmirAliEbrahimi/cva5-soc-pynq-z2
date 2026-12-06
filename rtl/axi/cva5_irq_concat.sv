/*
 * cva5_irq_concat -- separate interrupt lines into the vector a PLIC takes.
 *
 * This exists for one reason. A block design connects a net to a whole pin, so
 * two devices' irq outputs cannot be attached to two bits of cva5_plic_axi's
 * irq_srcs; Vivado's answer is xlconcat, and removing Xilinx IPs is the point
 * of the exercise. This is the same thing, in one assignment, as an IP of our
 * own.
 *
 * Ports are named by PLIC source number rather than by bit index, because the
 * source number is what software uses and the two differ: RISC-V reserves
 * source 0 for "no interrupt", so irq_srcs[0] is source 1. cva5_plic_axi's own
 * header says the same thing from the other side.
 *
 * Keep sw/soc.h's PLIC_SRC_* in step with the order here. Two sources
 * swapped is invisible in synthesis, costs nothing in area or timing, and
 * shows up on hardware as a device whose interrupt is attributed to another
 * one. Check 8 of sw/csrs.c claims a source by number and compares it, which
 * is the only thing in this repository that would catch it.
 *
 * Three inputs: the UART's receive interrupt, the SPI's end-of-transfer, and
 * the accelerator's result-ready. The last two are optional, because the SPI
 * and the accelerator are: scripts/soc_config.tcl decides what is built, and
 * HAS_SRC2 and HAS_SRC3 are how that is said here.
 *
 * A parameter zeroes the BIT rather than removing the PORT, which is the part
 * worth explaining. A block design connects nets, and the only way to hold a
 * pin low without a net is Xilinx's xlconstant. So irq_srcs is three bits
 * whatever is built, the PLIC is always built with NUM_SOURCES 3, and the
 * zero for an absent device comes from in here where it costs nothing. Its
 * pin is then ignored, and the block design ties it to a real net so that
 * nothing floats: an unconnected input is a synthesis warning, and this tree
 * does not carry those.
 *
 * Holding NUM_SOURCES at 3 regardless is deliberate. Source numbers are what
 * software uses, so a build without the SPI must not renumber the
 * accelerator, or sw/soc.h would have to change with the configuration.
 *
 * Combinational and clockless on purpose. There is no state, so there is
 * nothing for ndmreset to hold down on a path the debugger uses, and the
 * device interrupts reach the PLIC in the same cycle they are raised.
 *
 * SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 */

module cva5_irq_concat #(
    //1 when the SPI is in the design and src2 is its interrupt.
    //0 when it is not: src2 is ignored and irq_srcs[1] is held low.
    parameter bit HAS_SRC2 = 1'b0,
    //1 when the accelerator is in the design and src3 is its interrupt.
    //0 when it is not: src3 is ignored and irq_srcs[2] is held low.
    parameter bit HAS_SRC3 = 1'b0
) (
    input  logic       src1,      //PLIC source 1 -- irq_srcs[0]
    input  logic       src2,      //PLIC source 2 -- irq_srcs[1], if HAS_SRC2
    input  logic       src3,      //PLIC source 3 -- irq_srcs[2], if HAS_SRC3
    output logic [2:0] irq_srcs
);

    assign irq_srcs = {HAS_SRC3 ? src3 : 1'b0, HAS_SRC2 ? src2 : 1'b0, src1};

endmodule
