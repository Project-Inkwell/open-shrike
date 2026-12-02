# open-shrike: your Verilog or VHDL on the Vicharak Shrike's FPGA.
#
#   make                build the bitstream (build/<TOP>/bitstream_spi.bin)
#   make flash          ... and put it and the firmware on the board
#   make monitor        watch the board's serial output
#   make sim            simulate the design's testbench, fpga/<name>_tb.v (or .vhd), and open the
#                       waveform in Surfer; make simulate only simulates
#   make clean          remove what the builds made
#
# Your own design:  make flash SRC=fpga/my.v      (or fpga/my.vhd: VHDL, through GHDL)
#                   TOP (module/entity) and PINS default to my and fpga/my.pcf; set them
#                   if yours differ: make flash SRC="fpga/a.vhd fpga/b.v" TOP=b PINS=fpga/b.pcf
# The examples:     fpga/examples/<name>/: blink and breathe, each as .v and .vhd, bist, and
#                   jtag (with its own firmware: make jtag)
#                   make flash SRC=fpga/examples/breathe/breathe.vhd
# Other firmware:   FW_SRC=<folder> builds the firmware from that folder instead of mcu/src
# Timing:           the build prints each clock's Fmax at the worst case and typical corners.
#                   SPEED=typical places and routes for the typical corner (default: worst)
# The bitstream comes from forgefpga-flow (the submodule): Yosys, nextpnr and
# the SLG47910's bitstream tools, in a container it builds the first time.
SRC   ?= fpga/examples/blink/blink.v
# The top module or entity, and the pin file, default to the first source's name.
TOP   ?= $(basename $(notdir $(firstword $(SRC))))
PINS  ?= $(basename $(firstword $(SRC))).pcf
BUILD ?= build/$(TOP)

# The container engine: podman or docker, whichever is installed (podman if both).
# ENGINE=docker or ENGINE=podman picks one; ENGINE=native runs on the host's tools instead
# (forgefpga-flow's install-native.sh builds them).
export ENGINE
# The corner to place and route for: worst (default) or typical.
export SPEED

FW    := mcu
# The firmware's source folder; mcu/lib (ShrikeFPGA) is there for any of them.
FW_SRC ?= $(FW)/src
export PLATFORMIO_SRC_DIR := $(abspath $(FW_SRC))
SPI   := $(BUILD)/bitstream_spi.bin
# What the bitstream was built from. It changes when SRC, TOP, PINS or SPEED do (blink.v and
# blink.vhd share build/blink), so switching between them rebuilds.
STAMP := $(BUILD)/inputs
INPUTS = $(TOP) $(PINS) $(SRC) $(SPEED)
FWBIN := $(FW)/data/bitstream_spi.bin

# Simulation. The testbench defaults to the first source's name with _tb, in the same language if
# there is one (blink.v: blink_tb.v, in the same folder); TB=... names another, and TB_TOP its top module or
# entity when that is not the file's name. The waveform is build/<TOP>/sim/<TB_TOP>.fst.
SRC1   := $(firstword $(SRC))
TB     ?= $(firstword $(wildcard $(basename $(SRC1))_tb$(suffix $(SRC1))) $(wildcard $(basename $(SRC1))_tb.*))
TB_TOP ?= $(basename $(notdir $(TB)))
SIMDIR := $(BUILD)/sim
WAVE   := $(SIMDIR)/$(TB_TOP).fst
SURFER ?= surfer

.PHONY: all bitstream flash bist jtag fs firmware monitor sim simulate clean FORCE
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
	$(MAKE) flash SRC=fpga/examples/bist/bist.v
	@echo "BIST running on board: LED solid ON = PASS, fast blink = FAIL."

jtag:
	$(MAKE) flash SRC=fpga/examples/jtag/jtag.v FW_SRC=fpga/examples/jtag/mcu
	@echo "JTAG adapter ready (XVC over USB serial): see fpga/examples/jtag/mcu/main.cpp"

# the bitstream into the board's file system, then the firmware that loads it
fs: $(SPI)
	mkdir -p $(FW)/data && cp $(SPI) $(FWBIN)
	pio run -d $(FW) -t uploadfs

firmware:
	pio run -d $(FW) -t upload

monitor:
	pio device monitor -b 115200

# Simulate, then open the waveform in Surfer with the testbench's signals shown.
sim: simulate
	@echo 'scope_add $(TB_TOP)' > $(SIMDIR)/$(TB_TOP).sucl
	@if command -v $(SURFER) >/dev/null 2>&1; then \
		echo "Opening $(WAVE) in Surfer"; \
		$(SURFER) --command-file $(SIMDIR)/$(TB_TOP).sucl $(WAVE) >/dev/null 2>&1 & \
	else \
		echo "The waveform is $(WAVE). To view it, install Surfer (https://surfer-project.org):" >&2; \
		echo "  cargo install --git https://gitlab.com/surfer-project/surfer.git surfer --locked" >&2; \
		echo "or a package for your system; then run make sim again, or: surfer $(WAVE)" >&2; \
	fi

simulate:
	@test -n "$(TB)" || { echo "no testbench for $(SRC1): write $(basename $(SRC1))_tb$(suffix $(SRC1)) (fpga/examples/blink/blink_tb.v shows how), or set TB=..." >&2; exit 1; }
	@test -f forgefpga-flow/sim.sh || { echo "forgefpga-flow is missing: git submodule update --init --recursive" >&2; exit 1; }
	./forgefpga-flow/sim.sh $(TB_TOP) $(SIMDIR) $(SRC) $(TB)

clean:
	rm -rf build $(FWBIN)
