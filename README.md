# open-shrike

Put your own logic on the FPGA of a Vicharak Shrike, with open-source tools only.

## You need

- [podman](https://podman.io) (or docker: add `ENGINE=docker` to every `make`)
- [PlatformIO](https://platformio.org): `pip install platformio`
- a Shrike, plugged in over USB

## Blink the LED

    git clone --recurse-submodules https://github.com/Project-Inkwell/open-shrike
    cd open-shrike
    make flash

The Shrike's LED now blinks once a second. The first `make` sets up the tools,
which takes a few minutes.

## Your own design

The repository has one directory for each chip on the board:

- `fpga/`: the logic, in Verilog, and a pin file saying which pin each port is on
- `mcu/`: the RP2040's firmware, which loads the logic into the FPGA

Write your design into `fpga/` (`fpga/my.v`, with a module `my`, and
`fpga/my.pins`, a copy of `fpga/blink.pins` to start from). Then:

    make flash SRC=fpga/my.v TOP=my PINS=fpga/my.pins

`fpga/` has two to start from: `blink` toggles the LED, `breathe` fades it in
and out.

## How it works

`make` turns your Verilog into a bitstream with
[forgefpga-flow](https://github.com/Project-Inkwell/forgefpga-flow), and puts
it and a small firmware on the Shrike's RP2040. The RP2040 loads the bitstream
into the FPGA whenever it starts.
