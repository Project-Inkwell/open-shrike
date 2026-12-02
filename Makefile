# open-shrike: your Verilog or VHDL on the Vicharak Shrike's FPGA.
#
#   make                build the bitstream (build/<TOP>/bitstream_spi.bin)
#   make flash          ... and put it and the firmware on the board
#   make monitor        watch the board's serial output
#   make clean          remove what the builds made
#
# Your own design:  make flash SRC=fpga/my.v      (or fpga/my.vhd: VHDL, through GHDL)
#                   TOP (module/entity) and PINS default to my and fpga/my.pcf; set them
#                   if yours differ: make flash SRC="fpga/a.vhd fpga/b.v" TOP=b PINS=fpga/b.pcf
# The examples:     blink and breathe, each as .v and .vhd: make flash SRC=fpga/breathe.vhd
# The bitstream comes from forgefpga-flow (the submodule): Yosys, nextpnr and
# the SLG47910's bitstream tools, in a container it builds the first time.
SRC   ?= fpga/blink.v
# The top module or entity, and the pin file, default to the first source's name.
TOP   ?= $(basename $(notdir $(firstword $(SRC))))
PINS  ?= $(basename $(firstword $(SRC))).pcf
BUILD ?= build/$(TOP)

# The container engine: podman or docker, whichever is installed (podman if both).
# ENGINE=docker or ENGINE=podman picks one; ENGINE=native runs on the host's tools instead
# (forgefpga-flow's install-native.sh builds them).
export ENGINE

FW    := mcu
SPI   := $(BUILD)/bitstream_spi.bin
# What the bitstream was built from. It changes when SRC, TOP or PINS do (blink.v and
# blink.vhd share build/blink), so switching between them rebuilds.
STAMP := $(BUILD)/inputs
INPUTS = $(TOP) $(PINS) $(SRC)
FWBIN := $(FW)/data/bitstream_spi.bin

.PHONY: all bitstream flash bist fs firmware monitor clean FORCE
# One at a time, even with -j: fs and firmware both upload over the same port.
.NOTPARALLEL:
all: bitstream

bitstream: $(SPI)
	@echo "Bitstream ready: $(SPI)"

$(STAMP): FORCE
	@mkdir -p $(BUILD)
	@echo '$(INPUTS)' | cmp -s - $@ || echo '$(INPUTS)' > $@

$(SPI): $(SRC) $(PINS) $(STAMP)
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
