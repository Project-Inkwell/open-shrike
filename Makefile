# open-shrike: your Verilog or VHDL on the Vicharak Shrike's FPGA.
#
#   make                build the bitstream (build/<TOP>/bitstream_spi.bin)
#   make flash          ... and put it and the firmware on the board
#   make monitor        watch the board's serial output
#   make simulate       run a testbench (fpga/<name>_tb.v or *.vhd)
#   make view           open the latest simulation's waveform in Surfer (does not simulate)
#   make clean          clear build directory
#

SRC   ?= fpga/examples/blink/blink.v
# The top module or entity, and the pin file, default to the first source's name.
TOP   ?= $(basename $(notdir $(firstword $(SRC))))
PINS  ?= $(basename $(firstword $(SRC))).pcf
BUILD ?= build/$(TOP)


export ENGINE   # ENGINE=docker, ENGINE=podman, ENGINE=native
export SPEED	# SPEED=worst, SPEED=typical


# Source files
FW    := mcu
FW_SRC ?= $(FW)/src
SPI   := $(BUILD)/bitstream_spi.bin
STAMP := $(BUILD)/inputs
INPUTS = $(TOP) $(PINS) $(SRC) $(SPEED)
FWBIN := $(FW)/data/bitstream_spi.bin

export PLATFORMIO_SRC_DIR := $(abspath $(FW_SRC))


# Simulation
SRC1   := $(firstword $(SRC))
TB     ?= $(firstword $(wildcard $(basename $(SRC1))_tb$(suffix $(SRC1))) $(wildcard $(basename $(SRC1))_tb.*))
TB_TOP ?= $(basename $(notdir $(TB)))
SIMDIR := $(BUILD)/sim
WAVE   := $(SIMDIR)/$(TB_TOP).fst
SURFER ?= surfer
# The waveform make view opens: the newest one any make simulate wrote.
LATEST_WAVE ?= $(firstword $(shell ls -t build/*/sim/*.fst 2>/dev/null))

.PHONY: all bitstream flash bist jtag fs firmware monitor view simulate clean FORCE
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
	$(MAKE) flash SRC=fpga/examples/bist/bist.v
	@echo "BIST running on board: LED solid ON = PASS, fast blink = FAIL."

jtag:
	$(MAKE) flash SRC=fpga/examples/jtag/jtag.v FW_SRC=fpga/examples/jtag/mcu
	@echo "JTAG adapter ready (XVC over USB serial): see fpga/examples/jtag/mcu/main.cpp"

# Load the FPGA bitstream into the MCU file system
fs: $(SPI)
	mkdir -p $(FW)/data && cp $(SPI) $(FWBIN)
	pio run -d $(FW) -t uploadfs

firmware:
	pio run -d $(FW) -t upload

monitor:
	pio device monitor -b 115200

view:
	@test -n "$(LATEST_WAVE)" || { echo "no simulation result in build/*/sim: run make simulate first" >&2; exit 1; }
	@echo 'scope_add $(basename $(notdir $(LATEST_WAVE)))' > $(basename $(LATEST_WAVE)).sucl
	@if command -v $(SURFER) >/dev/null 2>&1; then \
		echo "Opening $(LATEST_WAVE) in Surfer"; \
		$(SURFER) --command-file $(basename $(LATEST_WAVE)).sucl $(LATEST_WAVE) >/dev/null 2>&1 & \
	else \
		echo "The waveform is $(LATEST_WAVE). To view it, install Surfer (https://surfer-project.org):" >&2; \
		echo "  cargo install --git https://gitlab.com/surfer-project/surfer.git surfer --locked" >&2; \
		echo "or a package for your system; then run make view again, or: surfer $(LATEST_WAVE)" >&2; \
	fi

simulate:
	@test -n "$(TB)" || { echo "no testbench for $(SRC1): write $(basename $(SRC1))_tb$(suffix $(SRC1)) (fpga/examples/blink/blink_tb.v shows how), or set TB=..." >&2; exit 1; }
	@test -f forgefpga-flow/sim.sh || { echo "forgefpga-flow is missing: git submodule update --init --recursive" >&2; exit 1; }
	./forgefpga-flow/sim.sh $(TB_TOP) $(SIMDIR) $(SRC) $(TB)

clean:
	rm -rf build $(FWBIN)
