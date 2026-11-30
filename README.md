# open-shrike

An easy way to fully use the FPGA and MCU of the Vicharak Shrike dev board,
**with open-source tools only**.

## You need

- [podman](https://podman.io) (or docker: add `ENGINE=docker` to every `make`),
  or no container at all: Yosys plus a once-built nextpnr (`make native-tools`,
  then add `ENGINE=native` to every `make`)
- [PlatformIO](https://platformio.org): `pip install platformio`
- a Shrike, plugged in over USB

## Blink the LED

> Note: You have to use `--recursive-submodules`!

    git clone --recurse-submodules https://github.com/Project-Inkwell/open-shrike
    cd open-shrike
    make flash

The LED on the Shrike board should now blink once a second.
Note, when you first run `make` in this project the tools are automatically
set up, which may take a few minutes.

## How to build your own FPGA and microcontroller designs

The repository has one directory for each chip on the board:

- `fpga/`: the logic, in Verilog, and a pin file saying which pin each port is on
- `mcu/` holds the (C/CPP) code/firmware that will run on the RP2040 micro controller.
  This firmware also programs your FPGA during startup.

Write your design into `fpga/` (`fpga/my.v`, with a module `my`, and
`fpga/my.pins`, a copy of `fpga/blink.pins` to start from). Then:

    make flash SRC=fpga/my.v TOP=my PINS=fpga/my.pins

`fpga/` has two designs you can start from: `blink` toggles the LED,
and `breathe` fades the LED from bright to dim repeatedly at a couple KHz.

## How compilation for the FPGA works.

`make` turns your Verilog into a bitstream with
[forgefpga-flow](https://github.com/Project-Inkwell/forgefpga-flow), and puts
it and a small firmware on the Shrike's RP2040. The RP2040 loads the bitstream
into the FPGA whenever it starts.
