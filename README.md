# open-shrike

An easy way to fully use the FPGA and MCU of the Vicharak Shrike dev board,
**with open-source tools only**.

## You need

- [PlatformIO](https://platformio.org): `pip install platformio`
- a Shrike, plugged in over USB
- Optional: [podman](https://podman.io) or [docker](https://www.docker.com), whichever you
  have (or no container at all, see [Without a container](#without-a-container))
- Optional: [Surfer](https://surfer-project.org), to view the waveforms of a simulation
  (see [Simulate your design](#simulate-your-design))

## Blink the LED

    git clone --recurse-submodules https://github.com/Project-Inkwell/open-shrike
    cd open-shrike
    make flash

> Note: `--recurse-submodules` is needed. If you cloned without it, run
> `git submodule update --init --recursive` in `open-shrike`.

The LED on the Shrike board should now blink once a second.
Note, when you first run `make` in this project the tools are automatically
set up, which may take a few minutes.

## How to build your own FPGA and microcontroller designs

The repository has one directory for each chip on the board:

- `fpga/`: the logic, in Verilog, SystemVerilog, or VHDL (or mixed), and a pin file (PCF) saying which pin each port is on
- `mcu/` holds the (C/CPP) code/firmware that will run on the RP2040 micro controller.
  This firmware also programs your FPGA during startup, with `mcu/lib/ShrikeFPGA`,
  a small loader for the bitstream (`fpga.begin()`, then `fpga.load("/bitstream_spi.bin")`).

Write your design into `fpga/` (`fpga/my.v` or `fpga/my.vhd`, with a module/entity `my`, and
`fpga/my.pcf`, a copy of `fpga/examples/blink/blink.pcf` to start from). Then:

    make flash SRC=fpga/my.v                    # or SRC=fpga/my.vhd

`fpga/reference.pcf` lists everything a pin file can set (pins, pull-up resistors, drive
strength, the PLL, clocks and more), ready to copy into yours.

`TOP` (the top module or entity) and `PINS` (the pin file) default to the source's
name, `my` and `fpga/my.pcf`; set them when yours are named differently, e.g.
`make flash SRC="fpga/a.vhd fpga/b.v" TOP=b PINS=fpga/board.pcf`.

`fpga/examples/` has two designs you can start from, each in Verilog and in VHDL, in a
folder of its own: `blink` (`blink.v`, `blink.vhd`) toggles the LED, and `breathe`
(`breathe.v`, `breathe.vhd`) fades the LED from bright to dim repeatedly at a couple KHz.
Both versions of an example share its pin file, so to start in VHDL:

    make flash SRC=fpga/examples/blink/blink.vhd

VHDL goes through GHDL (VHDL-2008 by default), which lowercases names: name your ports
in lowercase, as the examples and their pin files do (a port `LED` would reach the pin
file as `led`).
There is also a self-contained hardware BIST (`make bist`, in `fpga/examples/bist/`) that
exercises `SLG_PLL`, `negedge` clocks (`CLK_9_INV`), BRAM, distributed LUTRAM (including
`RAM32M`), shift-register LUTs (`SRL16E`/`SRLC32E`), row-0 `inout`/electrical config,
dedicated IOB flip-flops, carry chains, and MUXF7/8 with no extra equipment
(leave GPIO0, GPIO1, and GPIO3 unconnected; LED solid ON = pass, fast blink = fail).

## The link between the RP2040 and the FPGA

Six FPGA pins are wired to the RP2040 on the board. The RP2040 loads the bitstream through
the first four, as SPI; after that, your design and your firmware can use all six to talk to
each other:

| FPGA   | RP2040 | while loading           | also on the RP2040 |
|--------|--------|-------------------------|--------------------|
| GPIO3  | GPIO2  | SPI SCK, to the FPGA    |                    |
| GPIO4  | GPIO1  | SPI CS, to the FPGA     | UART0 RX           |
| GPIO5  | GPIO3  | SPI MOSI, to the FPGA   |                    |
| GPIO6  | GPIO0  | SPI MISO, to the RP2040 | UART0 TX           |
| GPIO17 | GPIO15 |                         | I2C1 SCL           |
| GPIO18 | GPIO14 |                         | I2C1 SDA           |

GPIO17 and GPIO18 also go to the header pins, through 0 Ω resistors on the board: use them for
the RP2040 or for the header, not both. The pin-file lines for the link are in
`fpga/reference.pcf`, under "The link to the RP2040".

A design that needs its own firmware keeps it in a folder of its own, and `FW_SRC` builds that
instead of `mcu/src` (`mcu/lib`, with `ShrikeFPGA`, is there for both):

    make flash SRC=fpga/my.v FW_SRC=fpga/my_firmware

## A JTAG adapter

`fpga/examples/jtag/` turns the Shrike into a JTAG adapter: the RP2040 handles the USB
connection, and the FPGA does the JTAG. On the host it is a
[Xilinx Virtual Cable](https://github.com/Xilinx/XilinxVirtualCable) (XVC), which
openFPGALoader and Vivado (and OpenOCD builds with its `xvc` driver) can use. Put it on the
board with:

    make jtag

Then connect the target to the FPGA's GPIO7 (TCK), GPIO8 (TMS), GPIO9 (TDI), GPIO10 (TDO)
and GND, at 3.3 V. The USB serial port carries XVC; `socat` turns it into the TCP port the
tools expect:

    socat TCP-LISTEN:2542,reuseaddr,fork FILE:/dev/ttyACM0,raw,echo=0
    openFPGALoader -c xvc-client --ip 127.0.0.1 --port 2542 --detect

TCK runs at 1 MHz (`TCK_DIV` in `jtag.v`). The FPGA's LED lights while JTAG is in use; the
RP2040's LED is on when the FPGA answers, and blinks when it does not. `make sim
SRC=fpga/examples/jtag/jtag.v` simulates the FPGA side, with a small JTAG target.

## Simulate your design

Before putting a design on the board, you can run it in a simulator and look at its signals
over time in the [Surfer](https://surfer-project.org) waveform viewer:

    make sim                                      # blink, with fpga/examples/blink/blink_tb.v
    make sim SRC=fpga/examples/blink/blink.vhd    # the VHDL version

`make sim` runs the testbench next to the design: for `fpga/my.v` that is `fpga/my_tb.v`
(or `fpga/my_tb.vhd`); `TB=...` names another. A testbench makes the clock, drives the
inputs, checks the outputs, and ends the simulation (`$finish`, in VHDL `std.env.finish`),
as `fpga/examples/blink/blink_tb.v` shows. Every signal is recorded, so a Verilog testbench
needs no `$dumpfile` or `$dumpvars`.

The simulators (Icarus Verilog for Verilog, GHDL for VHDL) run in the same container as the
rest of the flow. The waveform goes to `build/<TOP>/sim/<testbench>.fst`, which `make sim`
opens in Surfer. Install Surfer on your computer, with a package for your system or with:

    cargo install --git https://gitlab.com/surfer-project/surfer.git surfer --locked

`make simulate` runs the simulation without opening Surfer. `SLG_PLL` and the LUT RAM and
shift-register cells (`RAM32M`, `SRL16E`, ...) have simulation models, so designs that use
them simulate too. A design that mixes Verilog and VHDL needs a Verilog testbench.

## How compilation for the FPGA works.

`make` turns your Verilog or VHDL into a bitstream with
[forgefpga-flow](https://github.com/Project-Inkwell/forgefpga-flow), and puts
it and a small firmware on the Shrike's RP2040. The RP2040 loads the bitstream
into the FPGA whenever it starts.

Each build ends with how fast each clock of your design can run:

    Fmax clk: 34.6 MHz worst case (FAIL at 50 MHz), 64.8 MHz typical

"Worst case" is the vendor's slowest chip at 85 °C and low voltage, which every chip
meets; "typical" is a chip at room temperature. Below the target (50 MHz, or what
`set_frequency` in the pin file says) is only a warning. A Shrike on your desk usually
runs near the typical speed, but only the worst case is guaranteed. `make SPEED=typical` places and routes for the typical
corner instead. A PLL (`SLG_PLL`) is checked against the datasheet's limits, and its
clock is timed at the frequency it runs at.

## Without a container

`ENGINE=native` runs the flow on the host's Yosys (0.70 or newer) and a nextpnr
that forgefpga-flow builds once:

    ./forgefpga-flow/install-native.sh
    make flash ENGINE=native

`make sim ENGINE=native` also needs Icarus Verilog (`iverilog`) and GHDL on the host.

This also works on Windows, in an MSYS2 UCRT64 shell; see
[forgefpga-flow](https://github.com/Project-Inkwell/forgefpga-flow) for what to install.
