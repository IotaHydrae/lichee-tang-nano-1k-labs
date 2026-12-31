PSRAM_BUILD := $(BUILD)/psram
PSRAM_SOURCES := $(abspath psram)
PSRAM_MAKEFILE := psram/Makefile
PSRAM_TIMEOUT ?= 1200

# Prefer the tools already prepared in this workspace, with system tools as fallback.
KIANV_TOOLS := $(ROOT)/build/kianv/tools
PSRAM_RISCV_BIN := $(KIANV_TOOLS)/riscv/usr/bin
PSRAM_LLVM := $(KIANV_TOOLS)/llvm/usr
PSRAM_LLVM_BIN := $(PSRAM_LLVM)/lib/llvm-21/bin
PSRAM_OPENOCD := $(KIANV_TOOLS)/openocd/usr
PSRAM_CROSS_PATH := $(if $(wildcard $(PSRAM_RISCV_BIN)/$(CROSS)gcc),$(PSRAM_RISCV_BIN):)
PSRAM_LLVM_PATH := $(if $(wildcard $(PSRAM_LLVM_BIN)/ld.lld),$(PSRAM_LLVM_BIN):)
OPENOCD ?= $(or $(wildcard $(PSRAM_OPENOCD)/bin/openocd),openocd)

PSRAM_CPU := $(filter-out $(RAM) rtl/cpu/kianv_angstrom_cpu.sv,$(CPU_COMMON)) \
            $(filter-out $(CPU_COMMON) rtl/cpu/kianv_angstrom_cpu.sv,$(CPU))
PSRAM_RTL := $(addprefix $(UPSTREAM)/,$(PSRAM_CPU) rtl/peripherals/machine_timer.sv \
            rtl/memory/qspi_memory_controller.sv $(QSPI_PADS) $(UART_LEDS))
PSRAM_SOC_FILES := $(addprefix $(UPSTREAM)/,rtl/peripherals/console_uart.sv \
            rtl/cpu/kianv_angstrom_cpu.sv rtl/soc/soc_address_map.sv rtl/soc/kianv_angstrom_soc.sv)
PSRAM_FIRMWARE := $(wildcard $(addprefix $(UPSTREAM)/firmware/,*.S *.c *.h *.ld)) $(UPSTREAM)/boards/icestick/profile.h
PSRAM_SBI_SOURCES := kianv_angstrom_bios_entry.S kianv_angstrom_trap.c kianv_angstrom_sv32.c \
                   kianv_angstrom_sbi.c kianv_angstrom_config_nor.c
PSRAM_MACHINE_FLAGS := $(addprefix -fcall-used-s,1 2 3 4 5 6 7 8 9 10 11)
PSRAM_STAGE_RTL := $(addprefix $(UPSTREAM)/,$(QSPI_PADS) rtl/memory/qspi_memory_controller.sv)
PSRAM_KERNEL := $(PSRAM_BUILD)/Image
PSRAM_ROMFS := $(PSRAM_BUILD)/rootfs.romfs

.PHONY: psram psram-boot psram-linux-images
psram: export PATH := $(PSRAM_CROSS_PATH)$(PATH)
psram: $(PSRAM_BUILD)/linux.fs $(PSRAM_BUILD)/stage-routed.json $(PSRAM_BUILD)/sbi.bin \
      $(PSRAM_BUILD)/ram.dtb

# Let upstream make check the Linux and Buildroot inputs before staging a fresh image.
psram-linux-images: private export PATH := $(PSRAM_CROSS_PATH)$(PSRAM_LLVM_PATH)$(PATH)
ifneq ($(PSRAM_LLVM_PATH),)
psram-linux-images: private export LD_LIBRARY_PATH := $(PSRAM_LLVM)/lib/x86_64-linux-gnu$(if $(LD_LIBRARY_PATH),:$(LD_LIBRARY_PATH))
endif
psram-linux-images: $(UPSTREAM)/boards/common/rtl.mk
	$(MAKE) -C "$(UPSTREAM)" BOARD=icestick CROSS="$(CROSS)" JOBS="$(JOBS)" build/Image build/rootfs.romfs
	cp "$(UPSTREAM)/build/Image" "$(PSRAM_KERNEL).tmp"
	mv "$(PSRAM_KERNEL).tmp" "$(PSRAM_KERNEL)"
	python3 psram/quiet_romfs.py "$(UPSTREAM)/build/rootfs.romfs" \
	    "$(UPSTREAM)/linux/rootfs/overlay/etc/profile.d/kianv-motd.sh" "$(PSRAM_ROMFS).tmp"
	mv "$(PSRAM_ROMFS).tmp" "$(PSRAM_ROMFS)"

psram-linux-images: | $(PSRAM_BUILD)

ifeq ($(abspath $(OPENOCD)),$(PSRAM_OPENOCD)/bin/openocd)
psram-boot: private export LD_LIBRARY_PATH := $(PSRAM_OPENOCD)/lib/x86_64-linux-gnu$(if $(LD_LIBRARY_PATH),:$(LD_LIBRARY_PATH))
endif
psram-boot: psram psram-linux-images
	python3 psram/boot.py "$(PSRAM_BUILD)" --openocd "$(OPENOCD)" --seconds "$(PSRAM_TIMEOUT)"

$(PSRAM_BUILD):
	mkdir -p "$@"

$(PSRAM_BUILD)/sbi.bin: $(UPSTREAM)/boards/common/rtl.mk $(PSRAM_FIRMWARE) \
                      psram/patches/sbi.patch $(PSRAM_MAKEFILE) | $(PSRAM_BUILD)
	mkdir -p "$(PSRAM_BUILD)/firmware"
	cp $(PSRAM_FIRMWARE) "$(PSRAM_BUILD)/firmware/"
	patch --batch -d "$(PSRAM_BUILD)/firmware" -p0 < psram/patches/sbi.patch
	cd "$(PSRAM_BUILD)/firmware" && \
	    $(CROSS)gcc -E -P -x assembler-with-cpp -I. kianv_angstrom_bios.ld -o ../sbi.ld && \
	    $(CROSS)gcc -I. -mabi=ilp32 -nostdlib -static -ffreestanding -mno-relax \
	        -fomit-frame-pointer $(PSRAM_MACHINE_FLAGS) -fno-pic -fno-pie \
	        -march=rv32i_zicsr -Os -Wall -Wextra -Werror -msmall-data-limit=0 \
	        -T../sbi.ld $(PSRAM_SBI_SOURCES) -o ../sbi.elf
	$(CROSS)objcopy -O binary "$(PSRAM_BUILD)/sbi.elf" "$@"

$(PSRAM_BUILD)/ram.dtb: psram/ram.dts $(PSRAM_BUILD)/sbi.bin $(PSRAM_MAKEFILE)
	$(CROSS)gcc -E -P -x assembler-with-cpp -I"$(PSRAM_BUILD)/firmware" \
	    -DKIANV_ROMFS_UNIT_ADDR=20400000 "$<" -o "$@.preprocessed"
	sed 's/@0x/@/g' "$@.preprocessed" > "$@.dts"
	dtc -I dts -O dtb -o "$@" "$@.dts"

$(PSRAM_BUILD)/linux-synth.json: $(UPSTREAM)/boards/common/rtl.mk $(PSRAM_RTL) $(PSRAM_SOC_FILES) \
                               psram/patches/rtl.patch psram/rtl/guarded_sram.sv \
                               psram/rtl/tiny_trace_top.sv rtl/unified_cache_bypass.sv \
                               scripts/abc-area.script $(PSRAM_MAKEFILE) | $(PSRAM_BUILD)
	mkdir -p "$(PSRAM_BUILD)/rtl"
	cp "$(UPSTREAM)/rtl/cpu/kianv_angstrom_cpu.sv" "$(PSRAM_BUILD)/rtl/debug_cpu.sv"
	cp "$(UPSTREAM)/rtl/peripherals/console_uart.sv" "$(PSRAM_BUILD)/rtl/debug_uart.sv"
	cp "$(UPSTREAM)/rtl/soc/soc_address_map.sv" "$(PSRAM_BUILD)/rtl/soc_address_map.sv"
	cp "$(UPSTREAM)/rtl/soc/kianv_angstrom_soc.sv" "$(PSRAM_BUILD)/rtl/debug_soc.sv"
	patch --batch -d "$(PSRAM_BUILD)/rtl" -p0 < psram/patches/rtl.patch
	yosys -Q -q -l "$(PSRAM_BUILD)/linux-synth.log" \
	    -p 'read_verilog -sv $(PSRAM_RTL) psram/rtl/guarded_sram.sv $(addprefix $(PSRAM_BUILD)/rtl/,debug_uart.sv debug_cpu.sv soc_address_map.sv debug_soc.sv) rtl/unified_cache_bypass.sv psram/rtl/tiny_trace_top.sv; $(SYNTH) -run begin:map_luts; opt -full; simplemap; abc -lut 4 -script scripts/abc-area.script; $(SYNTH) -run map_cells: -json $@'

$(PSRAM_BUILD)/linux-routed.json: $(PSRAM_BUILD)/linux-synth.json $(CST) scripts/pair-flops.py $(PSRAM_MAKEFILE)
	python3 scripts/pair-flops.py "$<" "$(PSRAM_BUILD)/linux-paired.json"
	nextpnr-himbaechel -q -l "$(PSRAM_BUILD)/linux-pnr.log" --device $(DEVICE) --freq 27 --seed 1 \
	    --vopt cst=$(CST) --vopt sspi_as_gpio --json "$(PSRAM_BUILD)/linux-paired.json" \
	    --write "$@" --report "$(PSRAM_BUILD)/linux-timing.json"

$(PSRAM_BUILD)/linux.fs: $(PSRAM_BUILD)/linux-routed.json $(PSRAM_MAKEFILE)
	gowin_pack -d GW1NZ-1 --sspi_as_gpio -o "$@" "$<"

# These words give synthesis a payload in all four block RAMs. The loader
# replaces the entire payload, including the header, before loading a chunk.
$(PSRAM_BUILD)/payload.hex: $(PSRAM_MAKEFILE) | $(PSRAM_BUILD)
	python3 -c 'words = [0x7f8000, 2046] + [(i * 0x9e3779b9) & 0xffffffff for i in range(1, 2047)]; print("".join(f"{word:08x}\n" for word in words), end="")' > "$@"

$(PSRAM_BUILD)/stage-synth.json: $(UPSTREAM)/boards/common/rtl.mk $(PSRAM_STAGE_RTL) \
                               $(PSRAM_BUILD)/payload.hex psram/rtl/psram_stage.sv \
                               rtl/unified_cache_bypass.sv $(PSRAM_MAKEFILE)
	cd "$(PSRAM_BUILD)" && yosys -Q -q -l stage-synth.log \
	    -p 'read_verilog -sv $(PSRAM_SOURCES)/rtl/psram_stage.sv $(PSRAM_STAGE_RTL) $(abspath rtl/unified_cache_bypass.sv); chparam -set SLOW 1 psram_stage; synth_gowin -top psram_stage -nowidelut -json $@'

$(PSRAM_BUILD)/stage-routed.json: $(PSRAM_BUILD)/stage-synth.json psram/psram_stage.cst $(PSRAM_MAKEFILE)
	nextpnr-himbaechel -q -l "$(PSRAM_BUILD)/stage-pnr.log" --device $(DEVICE) --freq 27 \
	    --vopt cst=psram/psram_stage.cst --vopt sspi_as_gpio --json "$<" --write "$@"
