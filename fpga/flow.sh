#!/usr/bin/env bash
# flow.sh <top> <pins> <out dir> <source>... - a design through the open
# toolchain to the image the RP2040 loads, <out dir>/bitstream_spi.bin:
#
#   yosys                  Verilog -> netlist.json (LUT6, CARRY4, flip-flops,
#                          latches as LUTs that feed back, memories on BRAM:
#                          the maps in fpga/synth/)
#   nextpnr-himbaechel     place and route on the slg47910 uarch (nextpnr/),
#                          its chipdb built from the database (db/)
#   fpga/tools/ (the bitstream tools, with the encoders in fpga/bitgen/)
#     hb_emit.py           nextpnr's names -> the vendor graph's node ids
#     route_bits.py        the routes -> the switch-matrix bits
#     emit_sdc.py          the placement -> each site's settings
#     pack.py              both -> the configuration image and the MCU image
#   fpga/mcu_image.py      the MCU image without its check words: the SPI
#                          bitstream the board's loader sends the chip
#
# Inside the image (make image) or a distrobox made from it, the tools run
# directly. Elsewhere this script runs itself in the image with $ENGINE
# (podman by default). The router does not always converge: a run that fails,
# or takes longer than NEXTPNR_TIMEOUT seconds (200), or whose routes the
# bitstream tools refuse, is tried again with the next of three seeds.
# nextpnr places for FREQ MHz (50, the on-chip oscillator).
set -euo pipefail

[[ $# -ge 4 ]] || { echo "usage: $0 <top> <pins> <out dir> <source>..." >&2; exit 1; }
REPO=$(cd "$(dirname "$0")/.." && pwd)
TOP=$1
PINS=$(realpath "$2")
OUT=$(realpath -m "$3")
shift 3
SRCS=""
# The directories the container reads the design from, besides the repository.
MOUNTS=(-v "$(dirname "$PINS"):$(dirname "$PINS"):ro")
for src in "$@"; do
    SRCS+="$(realpath "$src") "
    MOUNTS+=(-v "$(dirname "$(realpath "$src")"):$(dirname "$(realpath "$src")"):ro")
done
SYNTH=$REPO/fpga/synth
TOOLS=$REPO/fpga/tools
CHIPDB=$REPO/build/chipdb.json
ENGINE=${ENGINE:-podman}
IMAGE=${IMAGE:-localhost/shrike-starter}
[[ -d $REPO/db/slg47910 ]] || { echo "the submodules are missing: git submodule update --init" >&2; exit 1; }
mkdir -p "$OUT" "$(dirname "$CHIPDB")"

FLOW="
export FORGEFPGA=$REPO/db
[[ -f $CHIPDB ]] || python3 $TOOLS/gen_chipdb.py -o $CHIPDB
yosys -q -l yosys.log -p 'read_verilog -lib -specify +/xilinx/cells_sim.v +/xilinx/cells_xtra.v; read_verilog -lib $SYNTH/bram_cells.v; read_verilog -sv $SRCS; hierarchy -top $TOP; proc; flatten; tribuf -logic; synth -top $TOP -flatten -run :fine; memory_libmap -lib $SYNTH/brams.txt; techmap -map $SYNTH/bram_map.v; techmap -map +/techmap.v -map +/xilinx/arith_map.v -D LUT_SIZE=6; synth -lut 6 -run fine:; dfflegalize -cell \$_SDFFE_PP0P_ 0 -cell \$_SDFFE_PP1P_ 1 -cell \$_DFFE_PP0P_ 0 -cell \$_DFFE_PP1P_ 1 -cell \$_DLATCH_PP0_ x; opt_merge; abc -lut 6; opt_merge; techmap -map $SYNTH/latch_map.v; techmap -D LUT_WIDTH=6 -map +/xilinx/lut_map.v -map +/xilinx/ff_map.v; clean; write_json netlist.json'
for seed in 1 2 3; do
  : > tools.log
  timeout \${NEXTPNR_TIMEOUT:-200} nextpnr-himbaechel --device slg47910 -o pins=$PINS -o placement=placement_raw.json \
    -o routing=routing_raw.json --json netlist.json --freq \${FREQ:-50} --timing-allow-fail --seed \$seed > nextpnr.log 2>&1 &&
    python3 $TOOLS/hb_emit.py $CHIPDB placement_raw.json routing_raw.json placement.json routing.json 2> tools.log &&
    python3 $TOOLS/route_bits.py routing.json -o route.bin --lut-inputs lut_inputs.json 2>> tools.log && break
  [[ \$seed == 3 ]] && { tail -30 nextpnr.log; cat tools.log; exit 1; }
done
python3 $TOOLS/emit_sdc.py placement.json -o placed.sdc --lut-inputs lut_inputs.json
python3 $TOOLS/pack.py placed.sdc -o bitstream.bin --route-template route.bin --mcu bitstream_mcu.bin > pack.log
python3 $REPO/fpga/mcu_image.py bitstream_mcu.bin bitstream_spi.bin
grep -E 'Unmapped|Coverage' pack.log || true
"

if command -v nextpnr-himbaechel > /dev/null; then
    (cd "$OUT" && bash -euo pipefail -c "$FLOW")
else
    "$ENGINE" image inspect "$IMAGE" > /dev/null 2>&1 || "$ENGINE" build -t "$IMAGE" -f "$REPO/Containerfile" "$REPO"
    user=(--userns=keep-id)
    [[ $ENGINE == docker ]] && user=(--user "$(id -u):$(id -g)")
    "$ENGINE" run --rm --init "${user[@]}" -e NEXTPNR_TIMEOUT -e FREQ "${MOUNTS[@]}" -v "$REPO:$REPO" -v "$OUT:$OUT" -w "$OUT" "$IMAGE" bash -euo pipefail -c "$FLOW"
fi
echo "$OUT/bitstream_spi.bin"
