# shrike-starter

Get a design running on the Vicharak Shrike Lite board (Renesas SLG47910 FPGA +
RP2040 microcontroller) super quickly and without the vendor GUI.

## Table of contents

- [shrike-starter](#shrike-starter)
  - [Table of contents](#table-of-contents)
  - [Flow](#flow)
  - [What you need](#what-you-need)
  - [Quick start](#quick-start)
  - [Building your own design](#building-your-own-design)
  - [Pin file format](#pin-file-format)
  - [IMPORTANT: output enables](#important-output-enables)
  - [Make targets](#make-targets)
  - [Installation](#installation)
    - [Docker](#docker)
    - [A note on using distrobox](#a-note-on-using-distrobox)
  - [Layout](#layout)

## Flow

1. Verilog/VHDL is converted to an EDIF netlist using Yosys
2. The EDIF is consumed by the vendor PNR tool (`eda-placer`) to produce a bitstream
3. That bitstream is uploaded to a LittleFS filesystem on your RP2040 (the FS contains whatever you put in the )
4. PlatformIO handles Shrike/Arduino dependencies and compiles/flashes your MCU code.
5. Your MCU code loads the fpga bitstream from LittleFS and streams it to the FPGA via SPI on startup. (See `firmware/src/main.cpp`).

## What you need

> NOTE: All of the dependencies below (aside from the proprietary Renesas stuff) are included in the provided Dockerfile. See: [Installation](#installation)

1. **OSS CAD Suite**
   This provides `yosys` and `ghdl` (VHDL support in addition to Verilog).  
   https://github.com/YosysHQ/oss-cad-suite-build  
   Download it from the releases, extract it, and then run this to activate the tooling in your current shell:  
   ```sh
   source /path/to/oss-cad-suite/environment
   ```
2. **Python 3**
3. **PlatformIO**  
   This builds and uploads the RP2040 firmware. Installation:
   ```sh
   pip install platformio
   ```
4. **Renesas Go Configure Software Hub**  
   Only needed for the bundled `eda-placer` binary.  
   https://www.renesas.com/en/software-tool/go-configure-software-hub  
   Default installed location: `/usr/local/go-configure-sw-hub/bin/external/eda-placer/v23/eda-placer`  
   If yours differs, set `EFLX_COMPILER_INSTALL` to the directory containing it.

## Quick start

See: [Installation](#installation).

```
make            # build the flashable bitstream from the blink example
make flash      # build everything + upload bitstream and firmware to the board
make monitor    # watch the serial output (115200 baud)
```

The blink example targets the Shrike Lite pin-out, so a fresh board should blink.

## Building your own design

Point the variables at your sources:

```
make flash SRC=path/to/top.v TOP=top PINS=path/to/top.pins
```

`SRC` may list several files: `SRC="a.v b.v"`. VHDL works too -- just pass
`.vhd`/`.vhdl` files (handled through GHDL).

## Pin file format

One line per port (`#` starts a comment):

```
clock  clk     W          # design clock; side = W/N/E/S (which chip edge)
out    clk_en  0   25     # output pad at physical IOB (x=0,  y=25)
out    LED     31  6      # output pad at physical IOB (x=31, y=6)
out    LED_en  31  6      # second output on the same pad
in     btn     5   0      # input pad
```

`(x, y)` are physical IO-ring coordinates (both 0..31). Valid pads are the ones
listed in `fpga/chip/io_spec_template.txt`; anything else is rejected.

## IMPORTANT: output enables

Every SLG47910 output pad has an output-ENABLE that must be driven high, or the
buffer stays off and the pad floats to a dim mid-level (the classic "dimly lit,
never changing" symptom). So for each output you drive, add a companion enable
signal tied to 1 and map it to the SAME pad. The clock input likewise needs a
`clk_en` output asserted. See `fpga/example/blink.v`:

```
assign LED_en = 1'b1;   // enables the LED pad
assign clk_en = 1'b1;   // enables the clock
```

## Make targets

```
make            build the bitstream only (build/bitstream_spi.bin)
make fs         upload the bitstream into the board's LittleFS
make firmware   compile and upload the RP2040 firmware
make flash      fs + firmware (program the whole board)
make monitor    open the serial monitor
make clean      remove build outputs
```

## Installation

### Docker

```
docker build -t shrike-starter .

docker run --rm -it \
  -v $(pwd):/work \
  -v /usr/local/go-configure-sw-hub:/usr/local/go-configure-sw-hub:ro \
  --device=/dev/ttyACM0 \
  shrike-starter bash
```

The first `-v` mounts this repo; the second makes the vendor `eda-placer`
available inside the container. `--device` is only needed for `make flash` and
`make monitor` (talking to the board over USB).

### A note on using distrobox

For this workflow `distrobox` is much nicer than plain Docker: it builds on the
same image but integrates with your host, so the friction above disappears.

```sh
docker build -t shrike-starter .  # or: podman build ...
distrobox create --image shrike-starter --name shrike
distrobox enter shrike
```

Inside the box, `make flash` and `make monitor` just work:

* your home directory (and this repo) are mounted automatically -- no `-v`.
* USB devices are shared with the host -- no `--device`; the board's
  `/dev/ttyACM*` is visible directly.

The box is persistent, so install the vendor tool into it once and you are done:
extract the Renesas Go Configure Software Hub so `eda-placer` lands at its
default path inside the box (or anywhere, and set `EFLX_COMPILER_INSTALL`). After
that, entering the box gives you the complete toolchain -- synth, vendor PnR, and
board programming -- from a single `make`.

## Layout

```
shrike-starter/
  Makefile              one entry point for the whole flow
  Dockerfile            oss-cad-suite + python + platformio
  fpga/
    synth.sh            Yosys: Verilog/SV/VHDL -> EDIF
    gen_io_spec.py      pin file -> io_spec for eda-placer
    run_pnr.py          headless eda-placer (place-route-bitstream)
    axi_to_spi.py       frame eda-placer output into the SPI bitstream
    chip/               chip-constant floorplan + IOB pad list
    example/            blink.{v,vhd,pins}
  firmware/
    platformio.ini      RP2040 (Pico) + earlephilhower core + Shrike library
    src/main.cpp        loads the bitstream into the FPGA on boot
    data/               the bitstream is staged here for upload
```