# open-shrike

An easy way to fully use the FPGA and MCU of the Vicharak Shrike dev board,
**with open-source tools only**.


## Table of contents

- [open-shrike](#open-shrike)
  - [Table of contents](#table-of-contents)
  - [Running a blinky design on the FPGA](#running-a-blinky-design-on-the-fpga)
  - [Prerequisites](#prerequisites)
  - [Using open-shrike without a container](#using-open-shrike-without-a-container)
  - [How to build your own designs](#how-to-build-your-own-designs)
  - [Pinout](#pinout)
  - [How the micro controller and the FPGA are connected on this board](#how-the-micro-controller-and-the-fpga-are-connected-on-this-board)
  - [Simulate your design](#simulate-your-design)
  - [How compilation for the FPGA works](#how-compilation-for-the-fpga-works)


## Running a blinky design on the FPGA

    git clone --recurse-submodules https://github.com/Project-Inkwell/open-shrike
    cd open-shrike
    make flash

> Note: `--recurse-submodules` is needed. If you cloned without it, run
> `git submodule update --init --recursive` in `open-shrike`.

The LED on the Shrike board should now blink once a second.
Note, when you first run `make` in this project the tools are automatically
set up, which may take a few minutes.


## Prerequisites

- [PlatformIO](https://platformio.org): `pip install platformio`
- a Shrike, plugged in over USB
- Optional: [podman](https://podman.io) or [docker](https://www.docker.com), whichever you
  have (or no container at all, see [Without a container](#without-a-container))
- Optional: [Surfer](https://surfer-project.org), to view the waveforms of a simulation
  (see [Simulate your design](#simulate-your-design))


## Using open-shrike without a container

`ENGINE=native` runs the flow on the host's Yosys (0.70 or newer) and a nextpnr
that forgefpga-flow builds once:

    ./forgefpga-flow/install-native.sh
    make flash ENGINE=native

`make simulate ENGINE=native` also needs Icarus Verilog (`iverilog`) and GHDL on the host.

This also works on Windows, in an MSYS2 UCRT64 shell; see
[forgefpga-flow](https://github.com/Project-Inkwell/forgefpga-flow) for what to install.


## How to build your own designs

- `fpga/` contains your FPGA logic (Verilog, SystemVerilog, VHDL, or mixed) and a .pcf pin file for configuring mapping from signals to pins
- `mcu/`: the RP2040 firmware (C/C++), which also loads the bitstream into the FPGA at startup

Put your design in `fpga/my.v` (or `.vhd`) with a top module `my`, copy
`fpga/examples/blink/blink.pcf` to `fpga/my.pcf`, then:

    make flash SRC=fpga/my.v


## Pinout

Reference pin mapping can be found in this file: [fpga/reference.pcf](fpga/reference.pcf)


![Pinout](docs/pinout.svg)

## How the micro controller and the FPGA are connected on this board

The MCU and FPGA are connected via six wires, that are used for configuring the FPGA,
but can also be used for exchanging data during execution.

| FPGA pin | RP2040 pin | during startup           | RP2040 peripheral on the pin, can be used after startup |
| -------- | ---------- | ------------------------ | ------------------------------------------------------- |
| GPIO3    | GPIO2      | SPI SCK, RP2040 -> FPGA  |                                                         |
| GPIO4    | GPIO1      | SPI CS, RP2040 -> FPGA   | UART0 RX, FPGA -> RP2040                                |
| GPIO5    | GPIO3      | SPI MOSI, RP2040 -> FPGA |                                                         |
| GPIO6    | GPIO0      | SPI MISO, FPGA -> RP2040 | UART0 TX, RP2040 -> FPGA                                |
| GPIO17   | GPIO15     | not used                 | I2C1 SCL                                                |
| GPIO18   | GPIO14     | not used                 | I2C1 SDA                                                |

FPGA GPIO17 and GPIO18 reach the RP2040 through 0 Ω resistors, and each of these two wires
is on the header twice: as F17 and IO15, and as F18 and IO14 (see [Pinout](#pinout)).
The pin-file lines for the link are in `fpga/reference.pcf`, under "The link to the RP2040".

A design that needs its own firmware keeps it in a folder of its own, and `FW_SRC` builds that
instead of `mcu/src` (`mcu/lib`, with `ShrikeFPGA`, is there for both):

    make flash SRC=fpga/my.v FW_SRC=fpga/my_firmware


## Simulate your design

Before putting a design on the board, you can run it in a simulator and look at its signals
over time in the [Surfer](https://surfer-project.org) waveform viewer:

    # simulate a design with the testbench of the same name (blink_tb.v)
    make simulate SRC=fpga/examples/blink/blink.vhd

    # simulate a design with a specific testbench
    make simulate SRC=fpga/examples/blink/blink.v TB=fpga/examples/blink/other_blink_tb.v
    
    # open the latest waveform in Surfer
    make view

You can either install surfer through your package manager, by downloading one of the
[prebuilt binaries](surfer-project.org), or like this:

    cargo install --git https://gitlab.com/surfer-project/surfer.git surfer --locked


## How compilation for the FPGA works

`make` turns your Verilog or VHDL into a bitstream with
[forgefpga-flow](https://github.com/Project-Inkwell/forgefpga-flow), and puts
it and a small firmware on the Shrike's RP2040. The RP2040 loads the bitstream
into the FPGA whenever it starts.

Each build ends with how fast each clock of your design can run:

    Fmax clk: 34.6 MHz worst case (FAIL at 50 MHz), 64.8 MHz typical

Chips have slight variations between production batches (and even within a batch),
so every FPGA behaves slightly differently. Even temperature affects how the FPGA
can behave. In order to guarantee that every chip definetly does what you want,
open-shrike uses a pessimistic model (the worst case) by default.

If you know that your chip will be in non-mission-critical applications, and will
sit around room temperature, you can use this command, to get a little more speed
out of it:

`make SPEED=typical` 
