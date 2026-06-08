#!/usr/bin/env bash
# synth.sh - synthesize Verilog / SystemVerilog / VHDL to an EDIF netlist for eda-placer.
#
#   usage: synth.sh <top-module> <out.edif> <src...>
#
# Verilog/SV go through Yosys' built-in frontend. VHDL goes through the GHDL
# plugin (yosys -m ghdl), which oss-cad-suite bundles. Don't mix VHDL and
# Verilog sources in one call.
set -euo pipefail

TOP="$1"; EDIF="$2"; shift 2
SRCS=("$@")
[ "${#SRCS[@]}" -gt 0 ] || { echo "synth.sh: no source files given" >&2; exit 1; }

# Flags match the known-good vendor netlist style: bracketed bus names
# (-pvector bra) and no I/O buffers / clock buffers / BRAM / DSP / LUTRAM /
# wide-LUT inference (the placer maps those itself).
SYNTH="synth_xilinx -family xc7 -noiopad -noclkbuf -nobram -nodsp -nolutram -nowidelut -top $TOP"

case "${SRCS[0],,}" in
  *.vhd|*.vhdl)
    yosys -m ghdl -p "
      ghdl --std=08 ${SRCS[*]} -e $TOP
      $SYNTH
      write_edif -pvector bra $EDIF
    " ;;
  *)
    yosys -p "
      read_verilog -sv ${SRCS[*]}
      $SYNTH
      write_edif -pvector bra $EDIF
    " ;;
esac
