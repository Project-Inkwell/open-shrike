# open-shrike: your Verilog on the Vicharak Shrike's FPGA.
#
#   make                build the bitstream (build/<TOP>/bitstream_spi.bin)
#   make flash          ... and put it and the firmware on the board
#   make monitor        watch the board's serial output
#   make clean          remove what the builds made
#
# Your own design:  make flash SRC=fpga/my.v TOP=my PINS=fpga/my.pins
# The bitstream comes from forgefpga-flow (the submodule): Yosys, nextpnr and
# the SLG47910's bitstream tools, in a container it builds the first time.
SRC   ?= fpga/blink.v
TOP   ?= blink
PINS  ?= fpga/blink.pins
BUILD ?= build/$(TOP)

# The container engine: podman, or docker; or native (host Yosys + `make native-tools`).
ENGINE ?= podman
export ENGINE

FW    := mcu
SPI   := $(BUILD)/bitstream_spi.bin
FWBIN := $(FW)/data/bitstream_spi.bin

.PHONY: all bitstream flash fs firmware monitor clean native-tools
all: bitstream

bitstream: $(SPI)
	@echo "Bitstream ready: $(SPI)"

$(SPI): $(SRC) $(PINS)
	./forgefpga-flow/flow.sh $(TOP) $(PINS) $(BUILD) $(SRC)

flash: fs firmware
	@echo "Done. Run 'make monitor' to watch the serial output."

# the bitstream into the board's file system, then the firmware that loads it
fs: $(SPI)
	mkdir -p $(FW)/data && cp $(SPI) $(FWBIN)
	pio run -d $(FW) -t uploadfs

firmware:
	pio run -d $(FW) -t upload

monitor:
	pio device monitor -b 115200

# nextpnr for ENGINE=native, built once into forgefpga-flow/build/native
native-tools:
	./forgefpga-flow/install-native.sh

clean:
	rm -rf build $(FWBIN)
