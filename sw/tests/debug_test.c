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
 * Debug module: the debugger of the testbench halts, inspects and resumes the control core of the first and of the
 * last tile, and every tile reads the debug ROM in its own slot and in the one of the next tile
 */

#include "magia_utils.h"
#include "tile_ctrl_utils.h"

#define VARS_OFFSET    (0x1000)      /* Counter, then the word that the debugger writes */
#define TURN_OFFSET    (0x1008)
#define DEBUGGER_REQ   (0xCCFE0000)  /* Test words in L2, see magia_vip */
#define DEBUGGER_VARS  (0xCCFE0004)
#define DEBUG_ROM_WORD (0x0180006F)  /* jal at the halt address */

#define TILE_L1(id, off) (mmio32(L1_BASE + (id)*L1_TILE_OFFSET + (off)))

static uint32_t debug_control_core(uint32_t hartid) {
    volatile uint32_t *vars = (volatile uint32_t *)(L1_LOCAL_BASE + VARS_OFFSET);
    uint32_t           sum  = 0;
    uint32_t           loops;

    vars[0] = 0;
    vars[1] = 0;
    mmio32(DEBUGGER_VARS) = (uint32_t)vars;
    mmio32(DEBUGGER_REQ)  = 0xDB000000u | hartid;
    for (loops = 1; vars[1] == 0; loops++) {
        vars[0] = loops;
        sum    += loops;
    }
    /* The registers of the core must survive the halt */
    if ((vars[1] & 0xFFFFFF00u) != 0xDEB06E00u || vars[0] != loops - 1 || sum != loops*(loops - 1)/2) {
        printf("Debugger word 0x%8x, counter %0d, loops %0d, sum %0d\n", vars[1], vars[0], loops, sum);
        return 1;
    }
    return 0;
}

int main(void) {
    uint32_t hartid = get_hartid();
    uint32_t next   = (hartid + 1) % NUM_HARTS;
    uint32_t last   = NUM_HARTS - 1;
    uint32_t errors = 0;

    if (mmio32(TILE_DEBUG_ROM(hartid)) != DEBUG_ROM_WORD || mmio32(TILE_DEBUG_ROM(next)) != DEBUG_ROM_WORD) {
        printf("Debug ROM: 0x%8x, next tile 0x%8x\n", mmio32(TILE_DEBUG_ROM(hartid)), mmio32(TILE_DEBUG_ROM(next)));
        errors++;
    }

    if (hartid == 0) {
        errors += debug_control_core(hartid);
        TILE_L1(last, TURN_OFFSET) = 0x600D600D;
    } else if (hartid == last) {
        while (TILE_L1(last, TURN_OFFSET) != 0x600D600D);
        errors += debug_control_core(hartid);
    }

    printf("Debug module finished with %0d errors\n", errors);
    return errors;
}
