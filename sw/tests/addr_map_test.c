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
 * First and last address of every range of the map, from the control core and from the iDMA.
 * The accesses that must fault are in addr_map_err_test.c
 */

#include "magia_utils.h"
#include "magia_coll_utils.h"
#include "event_unit_utils.h"
#include "idma_mm_utils.h"
#include "mailbox_utils.h"

#define L1_LAST_WORD   (MAGIA_TILE_L1_SIZE - 4)
#define L2_FIRST       (MAGIA_L2_BASE_ADDR)
#define L2_SLICE       (0x80000000u / MESH_Y_TILES)  /* L2 range of one row of the mesh */
#define DMA_LEN        (64)
#define DMA_TOP        (0x100)  /* Leaves the last bytes of a slice to the checks of the control core */
#define DMA_BUF        (L2_BASE + 0x00800000)
#define COLL_LAST_WORD (NARROW_COLL_SIZE - 4)
#define COLL_SOURCE    (0)

/* Globals are in the L2, shared by all tiles: these live in the private stack region, below the stacks */
#define errors (mmio32(STACK_START + 0x1000))
#define round  (mmio32(STACK_START + 0x1004))

static void check(const char *what, uint32_t addr, uint32_t got, uint32_t expected) {
    if (got != expected) {
        printf("%s at 0x%8x: read 0x%8x, expected 0x%8x\n", what, addr, got, expected);
        errors++;
    }
}

static void check_word(const char *what, uint32_t addr, uint32_t pattern) {
    mmio32(addr) = pattern;
    check(what, addr, mmio32(addr), pattern);
}

/* Written through one address, read through the other */
static void check_same(const char *what, uint32_t addr_a, uint32_t addr_b, uint32_t pattern) {
    mmio32(addr_a) = pattern;
    check(what, addr_b, mmio32(addr_b), pattern);
    mmio32(addr_b) = ~pattern;
    check(what, addr_a, mmio32(addr_a), ~pattern);
}

static void barrier(void) {
    /* The AND of all the tiles lands in tile 0, which broadcasts the end of the round */
    round++;
    set_collective_mask(gen_collective_mask(ALL));
    set_collective_op(LSBAND);
    mmio32(NARROW_COLL_PAGE_ADDR(0, 4)) = round;
    if (get_hartid() == 0) {
        while (mmio32(NARROW_COLL_L1_ADDR(0, 4)) != round);
        set_collective_op(MULTICAST);
        mmio32(NARROW_COLL_PAGE_ADDR(0, 0)) = round;
    }
    while (mmio32(NARROW_COLL_L1_ADDR(get_hartid(), 0)) != round);
}

static void dma_copy(uint32_t l1_to_l2, uint32_t dst, uint32_t src) {
    idma_mm_conf_default_dir(l1_to_l2);
    idma_mm_set_addr_len_dir(l1_to_l2, dst, src, DMA_LEN);
    idma_mm_set_2d_params_dir(l1_to_l2, 0, 0, 1);
    idma_mm_set_3d_params_dir(l1_to_l2, 0, 0, 1);
    uint32_t id = idma_mm_start_transfer_dir(l1_to_l2, 0);
    while (idma_mm_get_done_id_dir(l1_to_l2, 0) != id);
}

int main(void) {
    uint32_t hartid = get_hartid();
    uint32_t next   = (hartid + 1) % NUM_HARTS;
    uint32_t own    = L1_BASE + hartid*L1_TILE_OFFSET;
    uint32_t remote = L1_BASE + next*L1_TILE_OFFSET;
    uint32_t tag    = 0xA5000000u | (hartid << 8);

    errors = 0;
    round  = 0;
    mmio32(NARROW_COLL_L1_ADDR(hartid, 0)) = 0;
    mmio32(NARROW_COLL_L1_ADDR(hartid, 4)) = 0;
    /* Collectives write every tile: all of them must have cleared the flags first */
    mmio32(own + SYNC_OFFSET) = 0x600D;
    for (uint32_t i = 0; i < NUM_HARTS; i++)
        while (mmio32(L1_BASE + i*L1_TILE_OFFSET + SYNC_OFFSET) != 0x600D);
    barrier();

    /* L1: the local alias and the own mesh window are the same memory */
    check_same("L1 first word", L1_LOCAL_BASE, own, tag | 1);
    check_same("L1 last word", L1_LOCAL_BASE + L1_LAST_WORD, own + L1_LAST_WORD, tag | 2);
    mmio8(L1_LOCAL_BASE + L1_LAST_WORD + 3) = 0x5A;
    check("L1 last byte", own + L1_LAST_WORD + 3, mmio8(own + L1_LAST_WORD + 3), 0x5A);

    /* One word per address bit, all written before any is read: two that fold together are seen */
    for (uint32_t off = 0x40; off < MAGIA_TILE_L1_SIZE; off <<= 1) mmio32(L1_LOCAL_BASE + off) = tag + off;
    mmio32(L1_LOCAL_BASE) = ~(tag | 1);
    mmio32(STACK_START)   = tag | 4;
    for (uint32_t off = 0x40; off < MAGIA_TILE_L1_SIZE; off <<= 1) check("L1 address bit", own + off, mmio32(own + off), tag + off);
    check("L1 first word", own, mmio32(own), ~(tag | 1));

    /* Stack: 0xF0000 follows the L1 in the TCDM and must not touch it; nothing runs on the Spatz stack here */
    check_word("L1 last word", L1_LOCAL_BASE + L1_LAST_WORD, tag | 3);
    check_word("Stack first word", STACK_START, tag | 4);
    check_word("Stack last word", STACK_END - 3, tag | 5);
    check("L1 last word after the stack", own + L1_LAST_WORD, mmio32(own + L1_LAST_WORD), tag | 3);
    check("L1 first word after the stack", own, mmio32(own), ~(tag | 1));

    /* L1 of the next tile, over the narrow NoC */
    barrier();
    check_word("Remote L1 first word", remote, tag | 6);
    check_word("Remote L1 last word", remote + L1_LAST_WORD, tag | 7);
    barrier();
    check("L1 written by the previous tile", own, mmio32(L1_LOCAL_BASE), (0xA5000000u | (((hartid + NUM_HARTS - 1) % NUM_HARTS) << 8)) | 6);

    /* L2: both ends and the borders between its slices; the print port sits just below the last bytes */
    for (uint32_t i = 0; i < MESH_Y_TILES; i++) {
        uint32_t slice = L2_FIRST + i*L2_SLICE;
        check_word("L2 slice first words", slice + 4*hartid, tag | 8);
        if (i > 0) check_word("L2 slice last words", slice - 4 - 4*hartid, tag | 9);
    }
    mmio8(0xFFFFFFFFu - hartid) = 0x30 + hartid;
    check("L2 last bytes", 0xFFFFFFFFu - hartid, mmio8(0xFFFFFFFFu - hartid), 0x30 + hartid);

    /* Control slots: every register that only stores a value, and the last one of each block */
    check_word("Collective mask", COLLECTIVE_MASK_OFFSET, 0xDEADBEEF);
    check_word("Collective op", COLLECTIVE_OP_OFFSET, 0x5);
    check_word("Cluster task binary", PULP_TASKBIN, tag | 10);
    check_word("Cluster data", PULP_DATA, tag | 11);
    check_word("Cluster return", PULP_RETURN, tag | 12);
    mmio8(PULP_RETURN + 1) = 0x77;
    check("Cluster return, one byte", PULP_RETURN, mmio32(PULP_RETURN), ((tag | 12) & 0xFFFF00FF) | 0x7700);
    check("Cluster return, byte read", PULP_RETURN + 1, mmio8(PULP_RETURN + 1), 0x77);
    check_word("Spatz task binary", SPATZ_CTRL_BASE + 0x0C, tag | 13);
    check_word("Spatz data", SPATZ_CTRL_BASE + 0x10, tag | 14);
    check("Cluster task binary after the others", PULP_TASKBIN, mmio32(PULP_TASKBIN), tag | 10);
    check("Cluster data after the others", PULP_DATA, mmio32(PULP_DATA), tag | 11);
    check("Collective mask after the others", COLLECTIVE_MASK_OFFSET, mmio32(COLLECTIVE_MASK_OFFSET), 0xDEADBEEF);
    check("Spatz task binary after the others", SPATZ_CTRL_BASE + 0x0C, mmio32(SPATZ_CTRL_BASE + 0x0C), tag | 13);
    check_word("HCI arbiter", HCI_ARB_CTRL, HCI_ARB_PRIO_NUM(1) | HCI_ARB_PRIO_DEN(2));
    mmio32(HCI_ARB_CTRL) = HCI_ARB_CTRL_DEFAULT;
    (void)mmio32(IDMA_BASE);
    check("RedMulE status", REDMULE_BASE + 0x0C, mmio32(REDMULE_BASE + 0x0C), 0);
    check("Boot ROM first word", ADDRMAP_BASE(LOCAL_SPATZ_BOOTROM), mmio32(ADDRMAP_BASE(LOCAL_SPATZ_BOOTROM)), 0x001912B7);
    /* The ROM holds 4 words and repeats them over its range */
    check("Boot ROM last word", ADDRMAP_END(LOCAL_SPATZ_BOOTROM) - 3, mmio32(ADDRMAP_END(LOCAL_SPATZ_BOOTROM) - 3), 0x00030067);

    /* iDMA on the wide NoC: next to the narrow-collective words of the L1, and the end of every L2 slice */
    for (uint32_t i = 0; i < DMA_LEN; i += 4) mmio32(DMA_BUF + hartid*DMA_LEN + i) = tag + i;
    barrier();
    dma_copy(0, own + MAGIA_TILE_L1_SIZE - DMA_LEN - DMA_LEN, DMA_BUF + hartid*DMA_LEN);
    for (uint32_t i = 1; i <= MESH_Y_TILES; i++)
        dma_copy(1, L2_FIRST + i*L2_SLICE - DMA_LEN*(hartid + 1) - DMA_TOP, L1_LOCAL_BASE + MAGIA_TILE_L1_SIZE - 2*DMA_LEN);
    barrier();
    dma_copy(0, STACK_START, remote + MAGIA_TILE_L1_SIZE - 2*DMA_LEN);
    for (uint32_t i = 0; i < DMA_LEN; i += 4) {
        check("iDMA, L2 to L1 end", own + MAGIA_TILE_L1_SIZE - 2*DMA_LEN + i, mmio32(own + MAGIA_TILE_L1_SIZE - 2*DMA_LEN + i), tag + i);
        for (uint32_t s = 1; s <= MESH_Y_TILES; s++) {
            uint32_t addr = L2_FIRST + s*L2_SLICE - DMA_LEN*(hartid + 1) - DMA_TOP + i;
            check("iDMA, L1 to L2 slice end", addr, mmio32(addr), tag + i);
        }
        check("iDMA, remote L1 to stack", STACK_START + i, mmio32(STACK_START + i), (0xA5000000u | (next << 8)) + i);
    }

    /* Narrow collective on the last word of the page */
    barrier();
    mmio32(NARROW_COLL_L1_ADDR(hartid, COLL_LAST_WORD)) = 0;
    barrier();
    if (hartid == COLL_SOURCE) {
        set_collective_mask(gen_collective_mask(ALL));
        set_collective_op(MULTICAST);
        mmio32(NARROW_COLL_PAGE_ADDR(hartid, COLL_LAST_WORD)) = 0xC011EC70;
    }
    while (mmio32(L1_LOCAL_BASE + NARROW_COLL_L1_OFFSET + COLL_LAST_WORD) == 0);
    check("Page last word", L1_LOCAL_BASE + L1_LAST_WORD, mmio32(L1_LOCAL_BASE + L1_LAST_WORD), 0xC011EC70);

    /* Mailbox: from the tile itself, then from the previous one */
    uint32_t letter0, letter1;
    eu_init();
    mailbox_init(hartid);
    mailbox_send(hartid, tag | 15, ~tag);
    mailbox_wait(hartid, &letter0, &letter1);
    check("Own mailbox letter 0", MAILBOX_BASE, letter0, tag | 15);
    check("Own mailbox letter 1", MAILBOX_BASE, letter1, ~tag);
    barrier();
    mailbox_send(next, hartid, ~hartid);
    mailbox_wait(hartid, &letter0, &letter1);
    check("Mailbox letter 0", MAILBOX_BASE, letter0, (hartid + NUM_HARTS - 1) % NUM_HARTS);
    check("Mailbox letter 1", MAILBOX_BASE, letter1, ~((hartid + NUM_HARTS - 1) % NUM_HARTS));
    check("Mailbox event cleared", EU_CORE_BUFFER, eu_check_events(EU_MAILBOX_RCV_MASK), 0);
    barrier();

    printf("Address map test finished with %0d errors\n", errors);
    return errors;
}
