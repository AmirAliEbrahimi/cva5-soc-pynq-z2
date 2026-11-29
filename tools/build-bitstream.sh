#!/bin/sh
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#
# Build the PYNQ-Z2 bitstream from nothing.
#
# Every run starts clean. The Vivado directory, both packaged IP repositories
# and the preload image are deleted and rebuilt, so the bitstream matches what
# is committed and nothing survives from a previous attempt. That costs the
# full synthesis and implementation time, around twenty minutes, which is the
# price of a result worth trusting.
#
# Usage, from anywhere:
#   tools/build-bitstream.sh
#
# JOBS sets the parallel job count and defaults to every core:
#   JOBS=4 tools/build-bitstream.sh
#
# Output, all under build/:
#   soc.bit            the bitstream
#   timing.rpt         post-route timing summary
#   utilization.rpt    post-route utilisation
#   <stage>.log        one Vivado log per stage
#
# Vivado's logs and journals go to build/ rather than the working directory, so
# a failed run leaves the repository clean and the evidence in one place.

set -e

cd "$(dirname "$0")/.."
ROOT=$(pwd)

JOBS=${JOBS:-$(nproc 2>/dev/null || echo 4)}

if ! command -v vivado >/dev/null 2>&1; then
    echo "vivado is not on PATH: source the Vivado settings script first" >&2
    exit 1
fi

if [ ! -f components/cva5/tools/elf-to-hw-init.py ]; then
    echo "components/cva5 is empty: run 'git submodule update --init --recursive'" >&2
    exit 1
fi

echo "==> clean"
rm -rf vivado build
mkdir -p build

# The image the bitstream preloads into main memory. Rebuilt rather than
# reused, because 'make -C sw clean' deliberately keeps ram.mif: losing it costs
# a Vivado rebuild, so it survives an ordinary clean. A build from scratch is
# the one case that does want a fresh one, otherwise the bitstream can carry a
# stale program while every source file on disk says otherwise.
#
# The old image is set aside rather than deleted, and dropped only once make has
# written a new one, so a toolchain that cannot build it does not also destroy
# the copy you had.
#
# And the result is checked. Make does not verify that a recipe wrote its
# target, so a rule whose commands all succeed without producing the file exits
# 0 and says nothing. Unchecked, that surfaces forty seconds later as a
# packaging error naming the wrong cause.
echo "==> preload image"
if [ -f sw/ram.mif ]; then
    mv sw/ram.mif build/ram.mif.prev
fi
make -C sw ram
if [ ! -f sw/ram.mif ]; then
    if [ -f build/ram.mif.prev ]; then
        mv build/ram.mif.prev sw/ram.mif
        echo "restored the previous sw/ram.mif" >&2
    fi
    echo "make -C sw ram did not write sw/ram.mif. Run it by hand to see why." >&2
    exit 1
fi
rm -f build/ram.mif.prev

stage() {
    name=$1
    shift
    echo "==> $name"
    vivado -mode batch -notrace \
        -log "$ROOT/build/$name.log" \
        -journal "$ROOT/build/$name.jou" \
        -source "$@"
}

# Three separate Vivado sessions, because each of these scripts creates and
# closes a project of its own and chaining them in one session leaves the
# wrong project current. Four startups cost about a minute against a twenty
# minute build.
stage package_core   scripts/package_as_ip_pynq_z2.tcl
stage package_periph scripts/package_openhw_ips.tcl
stage block_design   scripts/pynq_z2_sys.tcl
stage bitstream      scripts/bitstream.tcl -tclargs "$JOBS"

echo
echo "bitstream: build/soc.bit"
