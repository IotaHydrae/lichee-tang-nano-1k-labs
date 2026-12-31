.DEFAULT_GOAL := all
.DELETE_ON_ERROR:

OSS_CAD_SUITE ?= $(CURDIR)/.tools/oss-cad-suite
export PATH := $(OSS_CAD_SUITE)/bin:$(CURDIR)/.tools/bin:$(PATH)

DEVICE := GW1NZ-LV1QN48C6/I5
FAMILY := GW1NZ-1
BOARD := tangnano1k
EXAMPLE ?= blink
EXAMPLE_DIR := examples/$(EXAMPLE)

ifeq ($(EXAMPLE),kianv_angstrom)
KIANV_GOALS := all sim detect load smoke load-smoke image sim-linux psram psram-boot
.PHONY: $(KIANV_GOALS) kianv
$(KIANV_GOALS): kianv

# Share one make graph so parallel goals prepare the upstream tree once.
kianv:
	$(MAKE) -C $(EXAMPLE_DIR) $(or $(filter $(KIANV_GOALS),$(MAKECMDGOALS)),all)
else

TOP := $(EXAMPLE)
RTL := $(wildcard $(EXAMPLE_DIR)/rtl/*.v)
CST := $(EXAMPLE_DIR)/constraints/tangnano1k.cst
TESTBENCH := $(EXAMPLE_DIR)/sim/$(TOP)_tb.v
BUILD := build
BITSTREAM := $(BUILD)/$(TOP).fs

ifeq ($(EXAMPLE),psram_test)
# U6's SCK is on pin 6, which is also the FPGA's SSPI configuration clock.
NEXTPNR_OPTIONS := --vopt sspi_as_gpio
PACK_OPTIONS := --sspi_as_gpio
endif

.PHONY: all sim detect load

all: $(BITSTREAM)

$(BUILD):
	mkdir -p "$@"

$(BUILD)/$(TOP)-synth.json: $(RTL) Makefile | $(BUILD)
	yosys -Q -q -l "$(BUILD)/$(TOP)-synth.log" \
	    -p 'read_verilog $(RTL); synth_gowin -top $(TOP) -json $@'

$(BUILD)/$(TOP)-routed.json: $(BUILD)/$(TOP)-synth.json $(CST) Makefile
	nextpnr-himbaechel -q -l "$(BUILD)/$(TOP)-pnr.log" \
	    --device $(DEVICE) --freq 27 --vopt cst=$(CST) $(NEXTPNR_OPTIONS) \
	    --json "$<" --write "$@" --report "$(BUILD)/$(TOP)-timing.json"

$(BITSTREAM): $(BUILD)/$(TOP)-routed.json Makefile
	gowin_pack -d $(FAMILY) $(PACK_OPTIONS) -o "$@" "$<"

$(BUILD)/$(TOP)_tb.vvp: $(RTL) $(TESTBENCH) Makefile | $(BUILD)
	iverilog -g2012 -Wall -s $(TOP)_tb -o "$@" $(RTL) $(TESTBENCH)

sim: $(BUILD)/$(TOP)_tb.vvp
	vvp "$<"

detect:
	openFPGALoader --board $(BOARD) --detect

load: $(BITSTREAM)
	openFPGALoader --board $(BOARD) --write-sram "$<"

endif
