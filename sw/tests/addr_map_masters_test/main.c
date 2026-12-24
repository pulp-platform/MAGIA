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
 * The ranges of the map that the cluster cores and Spatz can reach, each core on its own words.
 * With FLAGS=-DERR_CASE=<n> one of them runs one forbidden access instead: the simulation must stop.
 */

#include "magia_utils.h"
#include "magia_coll_utils.h"
#include "event_unit_utils.h"
#include "cluster_utils.h"
#include "magia_spatz_utils.h"
#include "mailbox_utils.h"
#include "addr_list_utils.h"

#include "addr_map_masters_test_pulp_task_bin.h"
#include "addr_map_masters_test_task_bin.h"

#define NUM_MASTERS  (PULP_CORE_COUNT + 1)  /* The last one is Spatz */
#define SPATZ_MASTER (PULP_CORE_COUNT)
#define LISTS_OFFSET (0x00010000)
#define COLL_OFFSET  (0x100)                /* In the page, away from the words of the other tests */
#define ERR_TILE     (NUM_HARTS - 1)

static uint32_t tag(uint32_t hartid, uint32_t master, uint32_t entry) {
    return 0xA5000000u | (hartid << 16) | (master << 8) | entry;
}

static void sync_tiles(uint32_t round) {
    mmio32(L1_BASE + get_hartid()*L1_TILE_OFFSET + SYNC_OFFSET) = 0x600D0000u | round;
    for (uint32_t i = 0; i < NUM_HARTS; i++)
        while (mmio32(L1_BASE + i*L1_TILE_OFFSET + SYNC_OFFSET) < (0x600D0000u | round));
}

static void run_masters(volatile addr_list_t *lists) {
    cluster_dispatch_task_with_params(ADDR_MAP_PULP_TASK, (uint32_t)lists);
    cluster_wait_done_eu();
    eu_enable_events(EU_SPATZ_DONE_MASK);
    spatz_run_task_with_params(ADDR_MAP_SPATZ_TASK, (uint32_t)&lists[SPATZ_MASTER]);
    eu_wait_spatz_wfe(EU_SPATZ_DONE_MASK);
}

#ifdef ERR_CASE
static void add_forbidden(volatile addr_list_t *lists, uint32_t own, uint32_t remote) {
    const uint32_t accesses[][2] = {
        {own + MAGIA_TILE_L1_SIZE,                 ADDR_LIST_R},  /* Own stack in the mesh window */
        {own + L1_TILE_OFFSET/2 - 4,               ADDR_LIST_W},
        {remote + MAGIA_TILE_L1_SIZE,              ADDR_LIST_R},
        {STACK_END + 1,                            ADDR_LIST_R},
        {own + 0x00100000,                         ADDR_LIST_W},  /* Tile control, reserved */
        {remote + NARROW_COLL_PAGE_OFFSET,         ADDR_LIST_R},  /* The page is write only */
        {ADDRMAP_END(LOCAL_SPATZ_BOOTROM) + 1,     ADDR_LIST_R},
        {MAGIA_L2_BASE_ADDR - 4,                   ADDR_LIST_W},
    };
    const uint32_t num_accesses = sizeof(accesses)/sizeof(accesses[0]);
    uint32_t       master       = ERR_CASE < num_accesses ? ERR_CASE % PULP_CORE_COUNT : SPATZ_MASTER;

    addr_list_add(&lists[master], accesses[ERR_CASE % num_accesses][0], accesses[ERR_CASE % num_accesses][1], 1);
    printf("Case %0d: %s 0x%8x from master %0d\n", ERR_CASE, accesses[ERR_CASE % num_accesses][1] == ADDR_LIST_W ? "write" : "read",
           accesses[ERR_CASE % num_accesses][0], master);
}
#endif

int main(void) {
    uint32_t              hartid = get_hartid();
    uint32_t              next   = (hartid + 1) % NUM_HARTS;
    uint32_t              prev   = (hartid + NUM_HARTS - 1) % NUM_HARTS;
    uint32_t              own    = L1_BASE + hartid*L1_TILE_OFFSET;
    uint32_t              remote = L1_BASE + next*L1_TILE_OFFSET;
    volatile addr_list_t *lists  = (volatile addr_list_t *)(own + LISTS_OFFSET);
    uint32_t              errors = 0;

    for (uint32_t m = 0; m < NUM_MASTERS; m++) lists[m].num = 0;

    eu_init();
    cluster_boot(PULP_BINARY_START);
    cluster_arm_done_event();
    spatz_init(SPATZ_BINARY_START);
    mmio32(own + SYNC_OFFSET) = 0;
    sync_tiles(1);

#ifdef ERR_CASE
    if (hartid == ERR_TILE) {
        add_forbidden(lists, own, remote);
        run_masters(lists);
        wait_nop(2000);
        printf("**ERROR**: the access did not stop the simulation\n");
        return 1;
    }
    return 0;
#endif

    for (uint32_t m = 0; m < NUM_MASTERS; m++) {
        uint32_t index    = 4*m;                       /* Word of this master in its tile */
        uint32_t l2_index = 4*(hartid*NUM_MASTERS + m);  /* and in the whole mesh */
        addr_list_add(&lists[m], L1_LOCAL_BASE + index, ADDR_LIST_RW, tag(hartid, m, 0));
        addr_list_add(&lists[m], L1_LOCAL_BASE + MAGIA_TILE_L1_SIZE - 4 - index, ADDR_LIST_RW, tag(hartid, m, 1));
        addr_list_add(&lists[m], own + 0x100 + index, ADDR_LIST_RW, tag(hartid, m, 2));
        addr_list_add(&lists[m], own + MAGIA_TILE_L1_SIZE - 0x100 - index, ADDR_LIST_RW, tag(hartid, m, 3));
        addr_list_add(&lists[m], STACK_START + 0x2000 + index, ADDR_LIST_RW, tag(hartid, m, 4));
        addr_list_add(&lists[m], remote + 0x200 + index, ADDR_LIST_RW, tag(hartid, m, 5));
        addr_list_add(&lists[m], remote + MAGIA_TILE_L1_SIZE - 0x200 - index, ADDR_LIST_RW, tag(hartid, m, 6));
        addr_list_add(&lists[m], MAGIA_L2_BASE_ADDR + l2_index, ADDR_LIST_RW, tag(hartid, m, 7));
        addr_list_add(&lists[m], 0xFFFFFFFCu - l2_index, ADDR_LIST_RW, tag(hartid, m, 8));
        addr_list_add(&lists[m], NARROW_COLL_PAGE_ADDR(next, COLL_OFFSET + index), ADDR_LIST_W, tag(hartid, m, 9));
        addr_list_add(&lists[m], ADDRMAP_BASE(LOCAL_SPATZ_BOOTROM), ADDR_LIST_R, 0x001912B7);
        if (m == 0 || m == SPATZ_MASTER)
            addr_list_add(&lists[m], MAILBOX_BASE + next*L1_TILE_OFFSET + (m == 0 ? MAILBOX_LETTER0_OFFSET : MAILBOX_LETTER1_OFFSET),
                          ADDR_LIST_RW, tag(hartid, m, 10));
    }

    /* An empty mask: the page of the next tile is the only destination */
    set_collective_mask(0);
    set_collective_op(MULTICAST);
    run_masters(lists);
    sync_tiles(2);

    for (uint32_t m = 0; m < NUM_MASTERS; m++) {
        for (uint32_t i = 0; i < lists[m].num; i++) {
            volatile addr_list_entry_t *entry = &lists[m].entry[i];
            if (entry->kind != ADDR_LIST_W && entry->rdata != entry->wdata) {
                printf("Master %0d at 0x%8x: read 0x%8x, expected 0x%8x\n", m, entry->addr, entry->rdata, entry->wdata);
                errors++;
            }
        }
        /* Seen by the control core at the addresses where they must have landed */
        const uint32_t landed[][2] = {
            {own + 4*m,                                          tag(hartid, m, 0)},
            {L1_LOCAL_BASE + 0x100 + 4*m,                        tag(hartid, m, 2)},
            {STACK_START + 0x2000 + 4*m,                         tag(hartid, m, 4)},
            {L1_LOCAL_BASE + 0x200 + 4*m,                        tag(prev, m, 5)},
            {L1_LOCAL_BASE + MAGIA_TILE_L1_SIZE - 0x200 - 4*m,   tag(prev, m, 6)},
            {L1_LOCAL_BASE + NARROW_COLL_L1_OFFSET + COLL_OFFSET + 4*m, tag(prev, m, 9)},
        };
        for (uint32_t i = 0; i < sizeof(landed)/sizeof(landed[0]); i++) {
            uint32_t got = mmio32(landed[i][0]);
            if (got != landed[i][1]) {
                printf("Written by master %0d at 0x%8x: read 0x%8x, expected 0x%8x\n", m, landed[i][0], got, landed[i][1]);
                errors++;
            }
        }
    }
    sync_tiles(3);

    printf("Address map from the cluster and Spatz finished with %0d errors\n", errors);
    return errors;
}
