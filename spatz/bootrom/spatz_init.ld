/*
 * Copyright (C) 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 * SPDX-License-Identifier: Apache-2.0
/*
 * Authors: Luca Balboni <luca.balboni10@studio.unibo.it>
 *
 * Spatz Boot ROM Linker Script for MAGIA Tile
 * 
 * Maps bootrom to 0x001C0000, in the local region of the tile.
 * The bootrom is synthesized as a hardware module (spatz_bootrom.sv) mapped via AXI slave.
 * 
 * Boot sequence:
 *   1. Spatz resets with PC = 0x001C0000 (SPATZ_BOOT_ADDR in magia_tile_pkg.sv)
 *   2. Bootrom initializes core (clear regs, setup interrupts)
 *   3. Bootrom waits for MEIP interrupt via WFI
 *   4. CV32 writes entry point to TASKBIN (0x19100C)
 *   5. CV32 triggers START (0x191008) → MEIP interrupt
 *   6. Bootrom reads TASKBIN and jumps to user program 
 */

SEARCH_DIR(.)
OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY
{
    bootrom : ORIGIN = 0x001C0000, LENGTH = 0x100  /* 256B */
}

SECTIONS
{
    .text.bootrom : {
        KEEP(*(.text.bootrom))
        *(.text)
        *(.text.*)
    } > bootrom

    .rodata : {
        *(.rodata)
        *(.rodata.*)
    } > bootrom

    /* Discard all other sections */
    /DISCARD/ : {
        *(.data)
        *(.data.*)
        *(.bss)
        *(.bss.*)
        *(.comment)
        *(.note.*)
    }
}
