# open-shrike: your Verilog or VHDL on the Vicharak Shrike's FPGA.
#
#   make flash EXAMPLE=blink     build examples/blink and put it on the board
#   make EXAMPLE=blink           only build its bitstream (build/blink/bitstream_spi.bin)
#   make simulate EXAMPLE=blink  run its testbench (examples/blink/fpga/blink_tb.v)
#   make view                    open the latest simulation's waveform in Surfer (does not simulate)
#   make monitor                 watch the board's serial output
#   make clean                   clear the build directory
#
# An example is a folder in examples/: fpga/ holds the design (<name>.v or .vhd, and <name>.pcf),
# mcu/ the RP2040 firmware. An example without fpga/ is firmware only. SRC, PINS and FW_SRC
# choose other files.

EXAMPLES     := $(sort $(notdir $(wildcard examples/*)))
EXAMPLE_DIR  := $(if $(EXAMPLE),$(wildcard examples/$(EXAMPLE)))
EXAMPLE_FPGA := $(EXAMPLE_DIR)/fpga/$(EXAMPLE)

SRC    ?= $(if $(EXAMPLE_DIR),$(firstword $(wildcard $(EXAMPLE_FPGA).v $(EXAMPLE_FPGA).sv $(EXAMPLE_FPGA).vhd)))
# The top module or entity, and the pin file, default to the first source's name.
TOP    ?= $(basename $(notdir $(firstword $(SRC))))
PINS   ?= $(basename $(firstword $(SRC))).pcf
# The firmware is in the mcu/ folder next to the design's fpga/ folder.
FW_SRC ?= $(if $(EXAMPLE_DIR),$(EXAMPLE_DIR)/mcu,$(dir $(firstword $(SRC)))../mcu)
BUILD  ?= build/$(TOP)


export ENGINE   # ENGINE=docker, ENGINE=podman, ENGINE=native
export SPEED	# SPEED=worst, SPEED=typical


# The PlatformIO project every example's firmware is built in, with the ShrikeFPGA library
FW    := mcu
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

.PHONY: all bitstream flash fs firmware monitor view simulate clean example design FORCE
.NOTPARALLEL:
all: bitstream

example:
ifeq ($(EXAMPLE_DIR)$(SRC),)
	@echo "$(if $(EXAMPLE),There is no example \"$(EXAMPLE)\".,Choose an example with EXAMPLE=<name>.)" >&2
	@echo "For example: make flash EXAMPLE=blink" >&2
	@echo "The examples: $(EXAMPLES)" >&2
	@exit 1
endif

design: example
ifeq ($(SRC),)
	@echo "examples/$(EXAMPLE) has no FPGA design, only firmware: make flash EXAMPLE=$(EXAMPLE) puts it on the board" >&2
	@exit 1
endif

bitstream: design $(SPI)
	@echo "Bitstream ready: $(SPI)"

# Check the actual checkouts, including changes to either nested submodule.
$(STAMP): FORCE
	@test -f forgefpga-flow/flow.sh || { echo "forgefpga-flow is missing: git submodule update --init --recursive" >&2; exit 1; }
	@mkdir -p $(BUILD)
	@set -e; { \
		echo '$(INPUTS)'; \
		for repo in forgefpga-flow forgefpga-flow/nextpnr forgefpga-flow/db; do \
			git -C "$$repo" rev-parse --verify HEAD; \
		done; \
	} > "$@.tmp"; \
	if cmp -s "$@.tmp" "$@"; then rm -f "$@.tmp"; else mv "$@.tmp" "$@"; fi

$(SPI): $(SRC) $(PINS) $(STAMP)
	./forgefpga-flow/flow.sh $(TOP) $(PINS) $(BUILD) $(SRC)

flash: example $(if $(SRC),fs) firmware
	@echo "Done. Run 'make monitor' to watch the serial output."

# Load the FPGA bitstream into the MCU file system
fs: design $(SPI)
	mkdir -p $(FW)/data && cp $(SPI) $(FWBIN)
	pio run -d $(FW) -t uploadfs

firmware: example
	@test -d $(FW_SRC) || { echo "no firmware in $(FW_SRC): set FW_SRC" >&2; exit 1; }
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

simulate: design
	@test -n "$(TB)" || { echo "no testbench for $(SRC1): write $(basename $(SRC1))_tb$(suffix $(SRC1)) (examples/blink/fpga/blink_tb.v shows how), or set TB=..." >&2; exit 1; }
	@test -f forgefpga-flow/sim.sh || { echo "forgefpga-flow is missing: git submodule update --init --recursive" >&2; exit 1; }
	./forgefpga-flow/sim.sh $(TB_TOP) $(SIMDIR) $(SRC) $(TB)

clean:
	rm -rf build $(FWBIN)
