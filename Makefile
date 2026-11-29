# Shrike dev board - end-to-end flow, open source from HDL to the board
#
#   Verilog --Yosys--> netlist --nextpnr (slg47910)--> placement, routes
#        --fpga/tools--> SPI bitstream --> firmware LittleFS --PlatformIO--> RP2040 --> FPGA
#
# Point these at your design (or override on the command line):
#   make SRC=fpga/example/blink.v TOP=blink PINS=fpga/example/blink.pins
# Each design builds in build/<TOP>.
SRC   ?= fpga/example/blink.v
TOP   ?= blink
PINS  ?= fpga/example/blink.pins
BUILD ?= build/$(TOP)

# The container engine and the image the toolchain runs in (make image).
ENGINE ?= podman
IMAGE  ?= localhost/shrike-starter
export ENGINE IMAGE

FW    := firmware
SPI   := $(BUILD)/bitstream_spi.bin
FWBIN := $(FW)/data/bitstream_spi.bin

.PHONY: all bitstream image fs firmware flash monitor clean
all: bitstream

## Verilog -> flashable SPI bitstream ($(SPI))
bitstream: $(SPI)
	@echo "Bitstream ready: $(SPI)"

## the toolchain's image: Yosys, nextpnr with the SLG47910's chipdb, Python, PlatformIO
image:
	$(ENGINE) build -t $(IMAGE) -f Containerfile .

## build everything and program the board (bitstream + firmware)
flash: fs firmware
	@echo "Done. Run 'make monitor' to watch the serial output."

## upload the design's bitstream to the board's LittleFS
fs: $(SPI)
	mkdir -p $(FW)/data && cp $(SPI) $(FWBIN)
	pio run -d $(FW) -t uploadfs

## compile and upload the RP2040 firmware
firmware:
	pio run -d $(FW) -t upload

## open the serial monitor
monitor:
	pio device monitor -b 115200

# synthesis, place and route, bitstream: fpga/flow.sh
$(SPI): $(SRC) $(PINS) fpga/flow.sh
	./fpga/flow.sh $(TOP) $(PINS) $(BUILD) $(SRC)

clean:
	rm -rf build $(FWBIN)
