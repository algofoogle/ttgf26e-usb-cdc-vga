#!/usr/bin/bash

# This is Anton's clunky helper for generating an FPGA bitstream & uploading it
# to the Tiny Tapeout FabricFox FPGA ASIC Simulator.

: "${TTFPGA:=/dev/ttyACM0}"
: "${TTCLOCK:=25175000}"
: "${TTYOSYSDIR:=$(realpath ~/asic/ttfpga/oss-cad-suite)}
: "${TTENVSH:=./env-ttgf26d.sh}
if ! which yosys; then
    echo "Attempting to load oss-cad-suite environment..."
    source $TTYOSYSDIR/environment
fi

if ! which yosys; then
    echo "yosys not found; do you have ~/asic/ttfpga/oss-cad-suite?"
    exit 1
fi

if ! pip show librelane >/dev/null; then
    echo "TT local environment may not be loaded. Trying to load it now..."
    source "$TTENVSH"
fi

echo "Removing old build directory..."
rm -rf build/

echo "Hardening bitstream..."
if ! python3 tt/tt_fpga.py harden; then
    echo "HARDEN FAILED"
    exit 1
fi

echo "Uploading bitstream..."
if [[ ! -e "$TTFPGA" ]]; then
    echo "$TTFPGA does not exist. Available similar devices:"
    ls -ld /dev/ttyACM*
    echo "Try launching with: TTFPGA=$(ls -d1 /dev/ttyACM*) $0"
    exit 1
fi
echo "TTFPGA=$TTFPGA"
echo "TTCLOCK=$TTCLOCK"
python3 tt/tt_fpga.py configure --port "$TTFPGA" --upload --clockrate $TTCLOCK --set-default

