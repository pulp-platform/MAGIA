# Copyright (C) 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
# SPDX-License-Identifier: Apache-2.0
#
# PULP cluster task Makefile for MAGIA.
#
# Mirrors spatz/sw/Makefile: builds a position-independent flat binary
# from <TEST_NAME>'s pulp_task sources and packs it into
#   sw/kernel_pulp/headers_bin/<TEST_NAME>_pulp_task_bin.h
# so the main CV32 ELF can KEEP it inside the .pulp_binary section.
#
# Invocation (from top-level Makefile):
#   make -C sw/kernel_pulp TEST_NAME=<test> task="<task1> <task2>"
#                          PULP_TASK_DIR=<absolute path>

ISA      ?= riscv
ARCH     ?= rv
XLEN     ?= 32

zfinx ?= 1
XTEN_BASE := xcvalu_xcvbi_xcvbitmanip_xcvhwlp_xcvmac_xcvmem_xcvsimd_xcvelw
ifeq ($(zfinx),1)
  XTEN := imc_$(XTEN_BASE)_zfinx_zhinxmin
  XABI :=
else
  XTEN := imfc_$(XTEN_BASE)
  XABI := f
endif
CC      = riscv64-unknown-elf-gcc
OBJCOPY = riscv64-unknown-elf-objcopy
OBJDUMP = riscv64-unknown-elf-objdump
ABI  := ilp

TEST_NAME      ?= base_pulp_test
task           ?=
PULP_TASK_DIR  ?=

ARCH_FLAGS = -march=$(ARCH)$(XLEN)$(XTEN) -mabi=$(ABI)$(XLEN)$(XABI)
# -fPIE, not -fPIC
# -msmall-data-limit=0: never use gp/zero-relative addressing for globals.
#     Required because the PIC binary is linked with ORIGIN=0, so .sdata
#     symbols would otherwise be accessed via `lw rd, imm(zero)`, which
#     hits MMIO addresses (iDMA CTRL at 0x180000-0x1803FF) instead of the
#     embedded binary's relocated data section.
# -mno-relax: prevent the linker from collapsing auipc+addi back into li
#     for small absolute values (would also break PIC at runtime).
# -fno-jump-tables: switch statements otherwise compile to a jump table
#     whose base address is referenced ABSOLUTELY (e.g. `li a4, 0x618`).
#     Since this binary is linked at ORIGIN=0 but copied/relocated to
#     0x8C00_xxxx at runtime without a dynamic loader, that absolute base
#     is never fixed up: the indirect jump lands in unmapped space and the
#     cluster icache stalls forever on a fill that loops in the NoC.
#     Forcing compare-chains keeps every branch PC-relative (PIC-safe).
#     Affects both mesh_dv settings.
CFLAGS     = $(ARCH_FLAGS) -O2 -g -Wall -Wextra -Wno-unused-parameter \
             -Wno-unused-variable -Wno-unused-function -Wundef \
             -ffunction-sections -fdata-sections \
             -fPIE -mcmodel=medany \
             -fno-jump-tables \
             -fno-delete-null-pointer-checks \
             -msmall-data-limit=0 \
             -mno-relax \
             -nostartfiles -nostdlib \
             -DPULP_CORE_COUNT=$(PULP_CORE_COUNT) \
             -DCV32E40PX -U__riscv__
CFLAGS    += -I../utils -I../../hw/include -I.

LDFLAGS   = $(ARCH_FLAGS) -nostartfiles -nostdlib \
            -Wl,--no-relax \
            -Wl,--gc-sections -Wl,--allow-multiple-definition \
            -Wl,-T,$(KERNEL_DIR)/pulp_program.ld
comma := ,
TASK_UNDEF_FLAGS = $(foreach t,$(task),-Wl$(comma)--undefined=$(t))

PULP_CORE_COUNT ?= 8

BINARY_NAME = $(TEST_NAME)_pulp_task_bin
HEADER_NAME = $(TEST_NAME)_pulp_task_bin

BIN_DIR    = bin
HEADER_DIR = headers_bin
KERNEL_DIR = .

# Task source files (resolved against PULP_TASK_DIR if provided, otherwise
# expected to be space-separated absolute/relative paths).
ifeq ($(PULP_TASK_DIR),)
TASK_SRCS = $(task)
else
TASK_SRCS = $(addprefix $(PULP_TASK_DIR)/,$(addsuffix .c,$(task)))
endif

CRT0      = $(KERNEL_DIR)/pulp_crt0.S
CRT0_OBJ  = $(BIN_DIR)/$(TEST_NAME)_pulp_crt0.o
ELF       = $(BIN_DIR)/$(BINARY_NAME).elf
BIN       = $(BIN_DIR)/$(BINARY_NAME).bin
DUMP      = $(BIN_DIR)/$(BINARY_NAME).dump
HEADER    = $(HEADER_DIR)/$(HEADER_NAME).h

BIN2HEADER = ../../scripts/bin2header.py

.PHONY: all clean clean-test dirs bin header

all: bin
	@rm -f $(HEADER)
	@$(MAKE) header

bin: dirs $(BIN) $(DUMP)
header: dirs $(HEADER)

dirs:
	@mkdir -p $(BIN_DIR) $(HEADER_DIR)

$(CRT0_OBJ): $(CRT0)
	@echo "[PULP] Compiling crt0..."
	$(CC) $(ARCH_FLAGS) -I../utils -DPULP_CORE_COUNT=$(PULP_CORE_COUNT) -c -o $@ $(CRT0)

$(ELF): $(CRT0_OBJ) $(TASK_SRCS) $(KERNEL_DIR)/pulp_program.ld $(KERNEL_DIR)/Makefile
	@if [ -z "$(TASK_SRCS)" ]; then \
		echo "[PULP] ERROR: No task sources for task=$(task)"; \
		exit 1; \
	fi
	@echo "[PULP] Building ELF (tasks: $(task))"
	$(CC) $(CFLAGS) $(LDFLAGS) $(TASK_UNDEF_FLAGS) -o $@ $(CRT0_OBJ) $(TASK_SRCS)

# .bss goes in the blob, or crt0 zeroes whatever the CV32 links right after it
$(BIN): $(ELF)
	@echo "[PULP] Generating flat binary..."
	$(OBJCOPY) -O binary --set-section-flags .bss=alloc,load,contents $< $@

$(DUMP): $(ELF)
	@echo "[PULP] Generating disassembly..."
	$(OBJDUMP) -D -S $< > $@

$(HEADER): $(BIN) $(ELF)
	@echo "[PULP] Generating header..."
	@python3 $(BIN2HEADER) $(BIN) $(HEADER) \
		--name $(HEADER_NAME) \
		--section .pulp_binary \
		--address "dynamic (_pulp_binary_start)"
	@GUARD=$$(echo "$(HEADER_NAME)" | tr 'a-z' 'A-Z'); \
	sed -i "/#endif \/\* __$${GUARD}_H__ \*\//d" $(HEADER)
	@echo "" >> $(HEADER)
	@echo "/* Binary start address - defined by CV32 linker */" >> $(HEADER)
	@echo "extern uint32_t _pulp_binary_start;" >> $(HEADER)
	@echo "#define PULP_BINARY_START ((uint32_t)&_pulp_binary_start)" >> $(HEADER)
	@echo "" >> $(HEADER)
	@echo "/* PULP task entry points (offset from PULP_BINARY_START).            */" >> $(HEADER)
	@echo "/* Extracted from $(BINARY_NAME).elf: any global function whose name */" >> $(HEADER)
	@echo "/* contains \"task\" becomes a dispatchable entry point.              */" >> $(HEADER)
	@$(OBJDUMP) -t $(ELF) | \
		awk '$$2 == "g" && $$4 ~ /^\.text/ && $$NF ~ /task/ { \
			name = $$NF; upper = toupper(name); \
			printf "#define %s (PULP_BINARY_START + 0x%s)\n", upper, $$1 \
		}' >> $(HEADER)
	@echo "" >> $(HEADER)
	@GUARD=$$(echo "$(HEADER_NAME)" | tr 'a-z' 'A-Z'); \
	echo "#endif /* __$${GUARD}_H__ */" >> $(HEADER)

clean:
	rm -rf $(BIN_DIR) $(HEADER_DIR)

# Clean only the current test artifacts, so other tests can build in parallel
clean-test:
	rm -f $(ELF) $(BIN) $(DUMP) $(CRT0_OBJ) $(HEADER)

.PRECIOUS: $(ELF) $(BIN)
