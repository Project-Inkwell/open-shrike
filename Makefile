# Shrike dev board - end-to-end flow
#
#   Verilog/VHDL --Yosys--> EDIF --eda-placer--> SPI bitstream
#        --> firmware LittleFS --PlatformIO--> RP2040 --> FPGA
#
# Point these at your design (or override on the command line):
#   make SRC=fpga/example/blink.v TOP=blink PINS=fpga/example/blink.pins
SRC   ?= fpga/example/blink.v
TOP   ?= blink
PINS  ?= fpga/example/blink.pins
BUILD ?= build

# Directory holding the Renesas eda-placer binary (Go Configure Software Hub).
# Override if yours lives elsewhere.
EFLX_COMPILER_INSTALL ?= /usr/local/go-configure-sw-hub/bin/external/eda-placer/v23
export EFLX_COMPILER_INSTALL

FW    := firmware
EDIF  := $(BUILD)/netlist.edif
IO    := $(BUILD)/io_spec_in.txt
AXI   := $(BUILD)/EFLX_bitstream_AXI.log
SPI   := $(BUILD)/bitstream_spi.bin
FWBIN := $(FW)/data/bitstream_spi.bin

.PHONY: all bitstream fs firmware flash monitor clean
all: bitstream

## Verilog/VHDL -> flashable SPI bitstream ($(SPI))
bitstream: $(SPI)
	@echo "Bitstream ready: $(SPI)"

## build everything and program the board (bitstream + firmware)
flash: fs firmware
	@echo "Done. Run 'make monitor' to watch the serial output."

## upload the bitstream to the board's LittleFS
fs: $(FWBIN)
	pio run -d $(FW) -t uploadfs

## compile and upload the RP2040 firmware
firmware:
	pio run -d $(FW) -t upload

## open the serial monitor
monitor:
	pio device monitor -b 115200

# FPGA synthesis+pnr flow
$(EDIF): $(SRC) fpga/synth.sh | $(BUILD)
	./fpga/synth.sh $(TOP) $@ $(SRC)

$(IO): $(PINS) fpga/gen_io_spec.py fpga/chip/io_spec_template.txt | $(BUILD)
	python3 fpga/gen_io_spec.py $(PINS) $@

$(AXI): $(EDIF) $(IO) fpga/run_pnr.py | $(BUILD)
	python3 fpga/run_pnr.py $(EDIF) $(IO) $(BUILD)

$(SPI): $(AXI) fpga/axi_to_spi.py
	python3 fpga/axi_to_spi.py $(AXI) -o $@

# copy the bitstream into the firmware d
$(FWBIN): $(SPI)
	cp $(SPI) $@

$(BUILD):
	mkdir -p $(BUILD)

clean:
	rm -rf $(BUILD) $(FWBIN)
