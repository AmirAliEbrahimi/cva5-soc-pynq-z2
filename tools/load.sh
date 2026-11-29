#!/bin/sh
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#
# Load a program over JTAG and run it, with no interactive debugger.
#
#   tools/load.sh sw/csrs.elf        load, verify, run
#   tools/load.sh -s sw/csrs.elf     load, verify, leave it halted at the entry
#
# -s is for attaching a debugger afterwards: the program is in memory and the
# PC is set, so the next OpenOCD and gdb session starts at the first
# instruction rather than wherever the board happened to be.
#
# The board must already be configured with build/soc.bit. This writes into
# main memory over the debug module's system bus, so it replaces whatever
# sw/ram.mif put there until the FPGA is configured again.
#
# OpenOCD claims the FTDI device exclusively. If this reports that it cannot
# open the adapter, another OpenOCD is still running.
#
# CROSS overrides the toolchain prefix used to read the ELF's entry point:
#
#   CROSS=riscv32-unknown-elf- tools/load.sh sw/hello.elf

set -e

CROSS=${CROSS:-riscv64-unknown-elf-}

stop=0
if [ "$1" = "-s" ]; then
    stop=1
    shift
fi

elf=$1
if [ -z "$elf" ] || [ ! -f "$elf" ]; then
    echo "usage: tools/load.sh [-s] <program.elf>" >&2
    exit 1
fi

# Resolved against the caller's directory before moving to the repository root,
# which is where the OpenOCD configs are. Without this, running the script from
# anywhere but the root looks for the program in the wrong place.
case "$elf" in
    /*) ;;
     *) elf="$PWD/$elf" ;;
esac

cd "$(dirname "$0")/.."

if ! command -v openocd >/dev/null 2>&1; then
    echo "openocd is not on PATH" >&2
    exit 1
fi

if ! command -v "${CROSS}readelf" >/dev/null 2>&1; then
    echo "${CROSS}readelf is not on PATH: set CROSS to your toolchain prefix" >&2
    exit 1
fi

# The entry point comes from the ELF rather than from a constant, so an image
# linked for the wrong address fails here instead of running from one.
# fpga_link.ld puts _start at APP_ENTRY, which is 0x80000040.
entry=$("${CROSS}readelf" -h "$elf" | awk '/Entry point address/ { print $NF }')
if [ -z "$entry" ]; then
    echo "no entry point in $elf: is it an ELF?" >&2
    exit 1
fi

if [ "$stop" -eq 1 ]; then
    act="reg pc $entry"
    what="halted at"
else
    act="resume $entry"
    what="running from"
fi

echo "==> $elf, $what $entry"

# verify_image reads the program back over the same path it was written on, so
# a system bus that writes nothing fails here rather than looking like a
# program that does nothing.
openocd -f openocd/pynq-z2-jtag.cfg -f openocd/cva5-pynq-z2.cfg \
    -c "init" \
    -c "halt" \
    -c "load_image $elf" \
    -c "verify_image $elf" \
    -c "$act" \
    -c "shutdown"

echo
if [ "$stop" -eq 1 ]; then
    echo "halted at $entry. Start OpenOCD and gdb to go on from there."
else
    echo "running from $entry. The console is PMOD JA at 115200 8N1."
fi
