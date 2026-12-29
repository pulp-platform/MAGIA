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
 * Tile control and print addresses, used by each tile on itself and on the next one: registers, boot of the
 * control cores, of Spatz and of the cluster, end of computation, clock gate of a running tile.
 * With tile0_boot=1 the testbench starts only tile 0, and the other ones start only if this test boots them
 */

#include "magia_utils.h"
#include "event_unit_utils.h"
#include "cluster_utils.h"
#include "magia_spatz_utils.h"
#include "tile_ctrl_utils.h"

#include "tile_ctrl_test_pulp_task_bin.h"
#include "tile_ctrl_test_task_bin.h"

#define ENTRY_POINT  (L2_BASE + 0x80)  /* boot_addr of the Makefile */
#define PRINT_RESET  (0xFFFF0004)
#define COUNT_OFFSET (0x1000)          /* Written by a running tile, seen by tile 0 */
#define GO_OFFSET    (0x1004)
#define SELF_OFFSET  (0x1008)
#define MARKS_OFFSET (0x1010)          /* One word for each cluster core, then Spatz */
#define STOP_NOPS    (3000)

#define TILE_L1(id, off) (mmio32(L1_BASE + (id)*L1_TILE_OFFSET + (off)))

#define CHECK(what, got, expected) do {                                                            \
        uint32_t got_ = (got), expected_ = (expected);                                             \
        if (got_ != expected_) {                                                                   \
            printf("%s: read 0x%8x, expected 0x%8x\n", what, got_, expected_);                     \
            errors++;                                                                              \
        }                                                                                          \
    } while (0)

static void sync_tiles(uint32_t round) {
    TILE_L1(get_hartid(), SYNC_OFFSET) = 0x600D0000u | round;
    for (uint32_t i = 0; i < NUM_HARTS; i++)
        while (TILE_L1(i, SYNC_OFFSET) < (0x600D0000u | round));
}

static uint32_t check_registers(uint32_t id, uint32_t tag) {
    const uint32_t crt0[] = {TILE_CRT0_CC_OFFSET, TILE_CRT0_SC_OFFSET, TILE_CRT0_PC_OFFSET};
    uint32_t       errors = 0;

    for (uint32_t i = 0; i < 3; i++) mmio32(TILE_CTRL_REG(id, crt0[i])) = tag | i;
    for (uint32_t i = 0; i < TILE_NUM_PRINT_ADDR; i++) {
        CHECK("PRINT_ADDR after reset", mmio32(TILE_PRINT_ADDR(id, i)), PRINT_RESET);
        mmio32(TILE_PRINT_ADDR(id, i)) = tag | (i << 4);
    }
    for (uint32_t i = 0; i < 3; i++) CHECK("CRT0", mmio32(TILE_CTRL_REG(id, crt0[i])), tag | i);
    for (uint32_t i = 0; i < TILE_NUM_PRINT_ADDR; i++) {
        CHECK("PRINT_ADDR", mmio32(TILE_PRINT_ADDR(id, i)), tag | (i << 4));
        mmio32(TILE_PRINT_ADDR(id, i)) = PRINT_RESET;
    }
    /* Byte strobes reach the registers */
    mmio8(TILE_PRINT_ADDR(id, 1) + 2) = 0x5A;
    CHECK("PRINT_ADDR byte", mmio32(TILE_PRINT_ADDR(id, 1)), (PRINT_RESET & 0xFF00FFFFu) | 0x005A0000u);
    mmio32(TILE_PRINT_ADDR(id, 1)) = PRINT_RESET;
    return errors;
}

/* Spatz and the cluster of the next tile start from here, their tile only gives them a task */
static uint32_t check_boot(uint32_t hartid, uint32_t next) {
    uint32_t errors = 0;
    uint32_t cc     = mmio32(TILE_CTRL_REG(next, TILE_FETCH_EN_OFFSET)) & TILE_CC;

    mmio32(TILE_CTRL_REG(next, TILE_CRT0_SC_OFFSET))  = SPATZ_BINARY_START;
    mmio32(TILE_CTRL_REG(next, TILE_CRT0_PC_OFFSET))  = PULP_BINARY_START;
    mmio32(TILE_CTRL_REG(next, TILE_FETCH_EN_OFFSET)) = cc | TILE_SC | TILE_PC;
    CHECK("FETCH_EN", mmio32(TILE_CTRL_REG(next, TILE_FETCH_EN_OFFSET)), cc | TILE_SC | TILE_PC);

    while (mmio32(SPATZ_READY) == 0);
    while ((mmio32(PULP_READY) & 1u) == 0);
    CHECK("Local BINARY", mmio32(PULP_BINARY), PULP_BINARY_START);
    sync_tiles(3);
    CHECK("EOC before the tasks", mmio32(TILE_CTRL_REG(next, TILE_EOC_OFFSET)), 0);
    sync_tiles(4);

    spatz_run_task_with_params(TILE_CTRL_SPATZ_TASK, L1_LOCAL_BASE + MARKS_OFFSET + 4*PULP_CORE_COUNT);
    tile_wait_eoc(next, TILE_SC);
    sync_tiles(5);
    CHECK("EOC after Spatz", mmio32(TILE_CTRL_REG(next, TILE_EOC_OFFSET)), TILE_SC);
    sync_tiles(6);
    cluster_dispatch_task_with_params(TILE_CTRL_PULP_TASK, L1_LOCAL_BASE + MARKS_OFFSET);
    tile_wait_eoc(next, TILE_PC);
    sync_tiles(7);
    CHECK("Spatz task", TILE_L1(hartid, MARKS_OFFSET + 4*PULP_CORE_COUNT), 0x5C5C5C5C);
    for (uint32_t i = 0; i < PULP_CORE_COUNT; i++)
        CHECK("Cluster task", TILE_L1(hartid, MARKS_OFFSET + 4*i), 0xC0C0C000u | i);

    /* The same value again clears EOC and does not start the cores a second time */
    mmio32(TILE_CTRL_REG(next, TILE_FETCH_EN_OFFSET)) = cc | TILE_SC | TILE_PC;
    CHECK("EOC cleared", mmio32(TILE_CTRL_REG(next, TILE_EOC_OFFSET)), 0);
    sync_tiles(8);
    CHECK("Cluster still ready", mmio32(PULP_READY) & 1u, 1);
    mmio32(TILE_CTRL_REG(hartid, TILE_EOC_OFFSET)) = TILE_CC;
    tile_wait_eoc(next, TILE_CC);
    return errors;
}

/* Tile 0 stops tile 1 while it counts, then tile 1 stops itself; the other ones do not touch it meanwhile */
static uint32_t check_clock_gate(uint32_t hartid) {
    uint32_t errors = 0;

    if (hartid == 0) {
        while (TILE_L1(1, COUNT_OFFSET) < 10);
        uint32_t before = TILE_L1(1, COUNT_OFFSET);
        tile_stop(1);
        wait_nop(STOP_NOPS);
        CHECK("CLK_GATE", mmio32(TILE_CTRL_REG(1, TILE_CLK_GATE_OFFSET)), TILE_CLK_GATE | TILE_CLK_GATED);
        tile_resume(1);
        while (mmio32(TILE_CTRL_REG(1, TILE_CLK_GATE_OFFSET)) != 0);
        uint32_t stopped = TILE_L1(1, COUNT_OFFSET);
        wait_nop(STOP_NOPS);
        uint32_t running = TILE_L1(1, COUNT_OFFSET);
        printf("Tile 1 counted %0d while stopped, %0d in the same time while running\n",
               stopped - before, running - stopped);
        if (running == stopped || 4*(stopped - before) > running - stopped) {
            printf("The clock gate did not stop the tile\n");
            errors++;
        }

        TILE_L1(1, GO_OFFSET) = 1;
        while (!(mmio32(TILE_CTRL_REG(1, TILE_CLK_GATE_OFFSET)) & TILE_CLK_GATED));
        wait_nop(STOP_NOPS);
        tile_resume(1);
        while (TILE_L1(1, SELF_OFFSET) != 1);
        for (uint32_t i = 2; i < NUM_HARTS; i++) TILE_L1(i, GO_OFFSET) = 1;
    } else if (hartid == 1) {
        for (uint32_t i = 1; TILE_L1(1, GO_OFFSET) == 0; i++) TILE_L1(1, COUNT_OFFSET) = i;
        mmio32(TILE_CTRL_REG(1, TILE_CLK_GATE_OFFSET)) = TILE_CLK_GATE;
        CHECK("CLK_GATE after a stop", mmio32(TILE_CTRL_REG(1, TILE_CLK_GATE_OFFSET)), 0);
        TILE_L1(1, SELF_OFFSET) = 1;
    } else {
        while (TILE_L1(hartid, GO_OFFSET) == 0);
    }
    return errors;
}

int main(void) {
    uint32_t hartid = get_hartid();
    uint32_t next   = (hartid + 1) % NUM_HARTS;
    uint32_t errors = 0;

    TILE_L1(hartid, COUNT_OFFSET) = 0;
    TILE_L1(hartid, GO_OFFSET)    = 0;
    TILE_L1(hartid, SELF_OFFSET)  = 0;
    for (uint32_t i = 0; i <= PULP_CORE_COUNT; i++) TILE_L1(hartid, MARKS_OFFSET + 4*i) = 0;

    if (hartid == 0) {
        for (uint32_t i = 1; i < NUM_HARTS; i++) {
            CHECK("CRT0_CC after reset", mmio32(TILE_CTRL_REG(i, TILE_CRT0_CC_OFFSET)), ENTRY_POINT);
            mmio32(TILE_CTRL_REG(i, TILE_FETCH_EN_OFFSET)) = TILE_CC;
        }
    }
    sync_tiles(1);

    errors += check_registers(hartid, 0xA5000000u | (hartid << 16));
    sync_tiles(2);
    errors += check_registers(next, 0x5A000000u | (hartid << 16));
    errors += check_boot(hartid, next);
    sync_tiles(9);
    if (NUM_HARTS > 1) errors += check_clock_gate(hartid);
    sync_tiles(10);

    printf("Tile control finished with %0d errors\n", errors);
    return errors;
}
