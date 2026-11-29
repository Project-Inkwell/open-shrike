# shrike-starter

Get a design running on the Vicharak Shrike Lite board (Renesas SLG47910 FPGA +
RP2040 microcontroller) with an open toolchain only: no vendor tools, no
vendor GUI.

## Table of contents

- [Flow](#flow)
- [What you need](#what-you-need)
- [Quick start](#quick-start)
- [Building your own design](#building-your-own-design)
- [Pin file format](#pin-file-format)
- [What the flow supports](#what-the-flow-supports)
- [Make targets](#make-targets)
- [Installation](#installation)
- [Layout](#layout)

## Flow

1. Yosys synthesizes the Verilog into LUTs, carry chains and flip-flops.
2. nextpnr places and routes it (its `himbaechel` architecture with the
   `slg47910` uarch, `nextpnr/`), on a chip database made from the device
   database (`db/`): the vendor's own routing graph, the template image, timing.
3. The bitstream tools (`fpga/tools/`) turn the placement and the routes into the
   chip's configuration bits, and frame them as the SPI bitstream the board
   loads.
4. That bitstream is uploaded to a LittleFS filesystem on the RP2040.
5. PlatformIO compiles and flashes the MCU code, which loads the bitstream from
   LittleFS and streams it to the FPGA via SPI on startup (`firmware/src/main.cpp`).

Steps 1 to 3 run in one container image (`make image`), so the only things
the host needs are a container engine and PlatformIO.

## What you need

1. **podman** (or docker: `make ENGINE=docker`).
2. **PlatformIO**, to build and upload the RP2040 firmware:
   ```sh
   pip install platformio
   ```
   The image has it too, for a distrobox (see [Installation](#installation)).
3. **The submodules** (`nextpnr`, `db`):
   ```sh
   git clone --recurse-submodules <this repo>
   # or, in a clone made without them:
   git submodule update --init
   ```
   `db` is the private Project-Inkwell/forgefpga-db: it needs access to it.

## Quick start

```
make image      # once: the toolchain's image (builds nextpnr, a few minutes)
make            # build the blink example's bitstream (build/blink/bitstream_spi.bin)
make flash      # upload the bitstream and the firmware to the board
make monitor    # watch the serial output (115200 baud)
```

The blink example targets the Shrike Lite: its LED toggles once a second. For
the LED fading in and out instead:

```
make flash SRC=fpga/example/breathe.v TOP=breathe PINS=fpga/example/breathe.pins
```

## Building your own design

Point the variables at your sources:

```
make flash SRC=path/to/top.v TOP=top PINS=path/to/top.pins
```

`SRC` may list several files: `SRC="a.v b.v"` (Verilog and SystemVerilog).
Each design builds in `build/<TOP>/`: `yosys.log`, `nextpnr.log` (its timing
estimate, for 50 MHz, is pessimistic) and `pack.log` are there.

## Pin file format

One line per port (`#` starts a comment):

```
set_clk clk     W0          # a clock input: W0 the 50 MHz on-chip oscillator,
                            # W1 the PLL, N0, N1, E0 (logic as clock)
set_io  LED     GPIO16      # a GPIO pad, numbered as the datasheet numbers them
set_io  clk_en  0 25        # any pad of the IO ring, by its IOB coordinates
```

A design clocked from the on-chip oscillator holds its enable on (pad `0 25`)
at 1, or the oscillator does not run (see `fpga/example/blink.v`). An output
pad's own enable needs no port: the flow holds it. A port declared `inout` and
driven by a tristate buffer becomes a pad that is driven, read or both.

## What the flow supports

On silicon so far: LUTs (LUT6 and pairs of LUT5), carry chains, flip-flops
with synchronous or asynchronous set or reset, latches, wide muxes (MUXF7,
MUXF8), the memory sites used as logic, the block RAM (512 x 8 slices, which
Yosys infers for memories without initial contents), the PLL (its controls as
pads named as the vendor names them: `PLL_CTRL_EN`, `PLL_CTRL_FBDIV[0]`, ...)
with PLL_LOCK and OSC_READY, logic as clock (one lane), GPIO inputs, outputs
and inout pads. Not yet: LUT RAM and shift registers in the memory sites
(Yosys builds memories with initial contents from flip-flops).

The block RAM needs care with this firmware: the Shrike library's loader
(`ShrikeFlash`) resets the FPGA with EN and PWR low together, after which the
block RAM reads 0 until the board loses power. A design's first load after
plugging the board in works.

## Make targets

```
make            build the bitstream only (build/<TOP>/bitstream_spi.bin)
make image      build the toolchain's image
make fs         upload the bitstream into the board's LittleFS
make firmware   compile and upload the RP2040 firmware
make flash      fs + firmware (program the whole board)
make monitor    open the serial monitor
make clean      remove build outputs
```

## Installation

The toolchain runs in its image: `make` runs `fpga/flow.sh`, which runs
itself in the image with podman (`ENGINE=docker` for docker). Build the image
once with `make image`, and again after updating a submodule.

### A note on using distrobox

The image can also be a distrobox, which integrates with the host: your home
directory is mounted, and USB devices (the board's `/dev/ttyACM*`) are shared.

```sh
make image
distrobox create --image localhost/shrike-starter --name shrike
distrobox enter shrike
```

Inside the box `fpga/flow.sh` runs the tools directly, and `make flash` and
`make monitor` just work.

## Layout

```
shrike-starter/
  Makefile              one entry point for the whole flow
  Containerfile         Yosys + nextpnr (slg47910, with its chip database) + Python + PlatformIO
  nextpnr/              nextpnr with the slg47910 uarch (Project-Inkwell/nextpnr, forgefpga)
  db/                   the device database (Project-Inkwell/forgefpga-db)
  fpga/
    flow.sh             Yosys -> nextpnr -> bitstream tools -> SPI bitstream
    mcu_image.py        pack.py's image without its check words, as the loader sends it
    synth/              Yosys's maps: block RAM, latches
    tools/              the bitstream tools: hb_emit, route_bits, emit_sdc, pack, gen_chipdb,
                        and bist.py (a design against its simulation, on the board)
    bitgen/             the switch-matrix encoders, transcribed from the vendor's placer
    example/            blink.{v,pins}, breathe.{v,pins}
  firmware/
    platformio.ini      RP2040 (Pico) + earlephilhower core + Shrike library
    src/main.cpp        loads the bitstream into the FPGA on boot
    data/               the bitstream is staged here for upload
  hw/                   the test bench: hw.py loads an image and captures the logic analyser,
                        firmware/ the RP2040's HITL firmware it talks to (pio run -e pico -t upload)
  docs/                 backend.md: what the flow supports and how; briefing.md: how it came about
```
