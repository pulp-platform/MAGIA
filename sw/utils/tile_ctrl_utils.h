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
 *
 * Author: Luca Balboni, Fondazione Chips-IT
 *
 * Global registers of a tile, reachable from every tile: tile control, debug module and print addresses
 */

#ifndef TILE_CTRL_UTILS_H
#define TILE_CTRL_UTILS_H

#include "magia_tile_utils.h"

#define TILE_CLK_GATE_OFFSET (0x00)
#define TILE_CRT0_CC_OFFSET  (0x04)
#define TILE_CRT0_SC_OFFSET  (0x08)
#define TILE_CRT0_PC_OFFSET  (0x0C)
#define TILE_FETCH_EN_OFFSET (0x10)
#define TILE_EOC_OFFSET      (0x14)

#define TILE_CTRL_REG(id, off)   (ADDRMAP_BASE(TILE_TILE_CTRL) + (id)*L1_TILE_OFFSET + (off))
#define TILE_PRINT_ADDR(id, n)   (ADDRMAP_BASE(TILE_PRINT_ADDR) + (id)*L1_TILE_OFFSET + 4*(n))
#define TILE_DEBUG_ROM(id)       (ADDRMAP_BASE(TILE_DEBUG) + (id)*L1_TILE_OFFSET + 0x800)
#define TILE_NUM_PRINT_ADDR      (MAGIA_TILE_PRINT_ADDR_SIZE/4)

/* Bits of CLK_GATE */
#define TILE_CLK_GATE  (1u << 0)
#define TILE_CLK_GATED (1u << 1)

/* Bits of FETCH_EN and EOC */
#define TILE_CC (1u << 0)
#define TILE_SC (1u << 1)
#define TILE_PC (1u << 2)

/* Returns once the isle of the tile is stopped */
static inline void tile_stop(uint32_t id) {
    mmio32(TILE_CTRL_REG(id, TILE_CLK_GATE_OFFSET)) = TILE_CLK_GATE;
    while (!(mmio32(TILE_CTRL_REG(id, TILE_CLK_GATE_OFFSET)) & TILE_CLK_GATED));
}

static inline void tile_resume(uint32_t id) {
    mmio32(TILE_CTRL_REG(id, TILE_CLK_GATE_OFFSET)) = 0;
}

/* Waits for all the bits of the mask */
static inline void tile_wait_eoc(uint32_t id, uint32_t mask) {
    while ((mmio32(TILE_CTRL_REG(id, TILE_EOC_OFFSET)) & mask) != mask);
}

#endif /*TILE_CTRL_UTILS_H*/
