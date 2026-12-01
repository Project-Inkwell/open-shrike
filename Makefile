# open-shrike: your Verilog on the Vicharak Shrike's FPGA.
#
#   make                build the bitstream (build/<TOP>/bitstream_spi.bin)
#   make flash          ... and put it and the firmware on the board
#   make monitor        watch the board's serial output
#   make clean          remove what the builds made
#
# Your own design:  make flash SRC=fpga/my.v TOP=my PINS=fpga/my.pcf
# The bitstream comes from forgefpga-flow (the submodule): Yosys, nextpnr and
# the SLG47910's bitstream tools, in a container it builds the first time.
SRC   ?= fpga/blink.v
TOP   ?= blink
PINS  ?= fpga/blink.pcf
BUILD ?= build/$(TOP)

# The container engine: podman or docker, whichever is installed (podman if both).
# ENGINE=docker or ENGINE=podman picks one; ENGINE=native runs on the host's tools instead
# (forgefpga-flow's install-native.sh builds them).
export ENGINE

FW    := mcu
SPI   := $(BUILD)/bitstream_spi.bin
FWBIN := $(FW)/data/bitstream_spi.bin

.PHONY: all bitstream flash bist fs firmware monitor clean
# One at a time, even with -j: fs and firmware both upload over the same port.
.NOTPARALLEL:
all: bitstream

bitstream: $(SPI)
	@echo "Bitstream ready: $(SPI)"

$(SPI): $(SRC) $(PINS)
	@test -f forgefpga-flow/flow.sh || { echo "forgefpga-flow is missing: git submodule update --init --recursive" >&2; exit 1; }
	./forgefpga-flow/flow.sh $(TOP) $(PINS) $(BUILD) $(SRC)

flash: fs firmware
	@echo "Done. Run 'make monitor' to watch the serial output."

bist:
	$(MAKE) flash SRC=fpga/bist.v TOP=bist PINS=fpga/bist.pcf
	@echo "BIST running on board: LED solid ON = PASS, fast blink = FAIL."

# the bitstream into the board's file system, then the firmware that loads it
fs: $(SPI)
	mkdir -p $(FW)/data && cp $(SPI) $(FWBIN)
	pio run -d $(FW) -t uploadfs

firmware:
	pio run -d $(FW) -t upload

monitor:
	pio device monitor -b 115200

clean:
	rm -rf build $(FWBIN)
