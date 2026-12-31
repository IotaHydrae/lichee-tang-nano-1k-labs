.DEFAULT_GOAL := all
.DELETE_ON_ERROR:

ROOT := $(abspath ../..)
OSS_CAD_SUITE ?= $(ROOT)/.tools/oss-cad-suite
export PATH := $(OSS_CAD_SUITE)/bin:$(ROOT)/.tools/bin:$(PATH)

BUILD := $(ROOT)/build/kianv-angstrom
UPSTREAM := $(BUILD)/upstream
REVISION := 39027f98429847d74cf2d6389a47d55ec0ec552c
ARCHIVE := $(BUILD)/$(REVISION).tar.gz
ARCHIVE_SHA256 := 961471a2aa22a8f078f47022a0f5117f58c2d1db55b8b8075f2d4b631a303354
PATCHES := $(wildcard patches/*.patch)

CROSS ?= riscv64-unknown-elf-
JOBS ?= 8
VERILATOR ?= verilator
LINUX_TIMEOUT_MS ?= 600000
DEVICE := GW1NZ-LV1QN48C6/I5
TOP := tangnano1k_kianv_top
CST := constraints/tangnano1k.cst
SYNTH := synth_gowin -top $(TOP) -nowidelut -noabc9 -noalu
RTL := rtl/$(TOP).sv rtl/unified_cache_bypass.sv
ASM_FLAGS := -march=rv32i_zifencei -mabi=ilp32 -mno-relax -nostdlib -static

# Keep the source list from the pinned checkout. Replace its cache locally.
ifneq ($(filter-out detect,$(or $(MAKECMDGOALS),all)),)
include $(UPSTREAM)/boards/common/rtl.mk
endif
UPSTREAM_RTL := $(addprefix $(UPSTREAM)/,$(filter-out rtl/memory/unified_cache.sv,$(SOC)) $(QSPI_PADS))

.PHONY: all detect load smoke load-smoke sim image sim-linux
.SECONDARY:

all: $(BUILD)/tangnano1k.fs

$(ARCHIVE):
	mkdir -p "$(@D)"
	curl -fsSL --retry 3 "https://codeload.github.com/splinedrive/kianv-angstrom/tar.gz/$(REVISION)" -o "$@.tmp"
	mv "$@.tmp" "$@"

$(UPSTREAM)/boards/common/rtl.mk: $(ARCHIVE) $(PATCHES)
	printf '%s  %s\n' '$(ARCHIVE_SHA256)' '$(ARCHIVE)' | sha256sum -c
	mkdir -p "$(UPSTREAM)"
	tar -xzf "$(ARCHIVE)" -C "$(UPSTREAM)" --strip-components=1
	@for patch_file in $(PATCHES); do patch --batch --forward -d "$(UPSTREAM)" -p1 < "$$patch_file" || exit; done
	test -s "$@"
	touch "$@"

$(BUILD)/smoke-synth.json: YOSYS_PARAMS := chparam -set SMOKE 1 -set BOOT_ROM_HEX "$(BUILD)/smoke.hex" $(TOP);
$(BUILD)/smoke-synth.json: $(BUILD)/smoke.hex

$(BUILD)/%-synth.json: $(UPSTREAM)/boards/common/rtl.mk $(UPSTREAM_RTL) $(RTL) scripts/abc-area.script Makefile
	yosys -Q -q -l "$(BUILD)/$*-synth.log" \
	    -p 'read_verilog -sv $(UPSTREAM_RTL) $(RTL); $(YOSYS_PARAMS) $(SYNTH) -run begin:map_luts; opt -full; simplemap; abc -lut 4 -script scripts/abc-area.script; $(SYNTH) -run map_cells: -json $@'

$(BUILD)/smoke.elf: sim/smoke.S Makefile
	mkdir -p "$(@D)"
	$(CROSS)gcc $(ASM_FLAGS) -Wl,-Ttext=0x20720000,--build-id=none "$<" -o "$@"

$(BUILD)/smoke.bin: $(BUILD)/smoke.elf
	$(CROSS)objcopy -O binary -j .text "$<" "$@"

$(BUILD)/smoke.hex: $(BUILD)/smoke.bin scripts/rom-hex.py
	python3 scripts/rom-hex.py "$<" "$@"

$(BUILD)/sim/Vkianv_tb: $(UPSTREAM)/boards/common/rtl.mk $(UPSTREAM_RTL) $(RTL) sim/kianv_tb.sv sim/qpi_model.sv Makefile
	$(VERILATOR) --binary --timing -j $(JOBS) -Wno-fatal --top-module kianv_tb \
	    --Mdir "$(BUILD)/sim" $(UPSTREAM_RTL) $(RTL) sim/kianv_tb.sv sim/qpi_model.sv

sim: $(BUILD)/sim/Vkianv_tb $(BUILD)/smoke.bin
	"$(BUILD)/sim/Vkianv_tb" +nor="$(BUILD)/smoke.bin" +offset=720000

sim-linux: image $(BUILD)/sim/Vkianv_tb
	stdbuf -oL "$(BUILD)/sim/Vkianv_tb" +nor="$(BUILD)/tangnano1k-nor.bin" \
	    '+expect=BusyBox ROMFS ready' +timeout_ms=$(LINUX_TIMEOUT_MS)

$(BUILD)/%-paired.json: $(BUILD)/%-synth.json scripts/pair-flops.py
	python3 scripts/pair-flops.py "$<" "$@"

$(BUILD)/%-routed.json: $(BUILD)/%-paired.json $(CST) Makefile
	nextpnr-himbaechel -q -l "$(BUILD)/$*-pnr.log" --device $(DEVICE) --freq 27 --seed 1 \
	    --vopt cst=$(CST) --vopt sspi_as_gpio \
	    --json "$<" --write "$@" --report "$(BUILD)/$*-timing.json"

$(BUILD)/%.fs: $(BUILD)/%-routed.json Makefile
	gowin_pack -d GW1NZ-1 --sspi_as_gpio -o "$@" "$<"

detect:
	openFPGALoader --board tangnano1k --detect

load: $(BUILD)/tangnano1k.fs
	openFPGALoader --board tangnano1k --write-sram "$<"

smoke: $(BUILD)/smoke.fs

load-smoke: $(BUILD)/smoke.fs
	openFPGALoader --board tangnano1k --write-sram "$<"

image: $(UPSTREAM)/boards/common/rtl.mk
	$(MAKE) -C "$(UPSTREAM)" BOARD=icestick CROSS="$(CROSS)" JOBS="$(JOBS)" build/pmod-nor.bin
	cp "$(UPSTREAM)/build/pmod-nor.bin" "$(BUILD)/tangnano1k-nor.bin.tmp"
	mv "$(BUILD)/tangnano1k-nor.bin.tmp" "$(BUILD)/tangnano1k-nor.bin"

include psram/Makefile
