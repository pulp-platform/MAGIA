/*
 * Copyright (C) 2023-2024 ETH Zurich and University of Bologna and Fondazione Chips-IT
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
 * Authors: Victor Isachi <victor.isachi@unibo.it>
 * 
 * MAGIA Tile Utils
 */

#ifndef MAGIA_TILE_UTILS_H
#define MAGIA_TILE_UTILS_H

#include <stdint.h>
#include "tinyprintf.h"
#include "magia_addrmap.h"


#define NUM_L1_BANKS (32)
#define WORDS_BANK   (8192)
#define BITS_WORD    (32)
#define BITS_BYTE    (8)

/* First and last address of a slot of the map (magia_addrmap.h, generated from hw/rdl) */
#define ADDRMAP_BASE(slot) (MAGIA_##slot##_BASE_ADDR)
#define ADDRMAP_END(slot)  (MAGIA_##slot##_BASE_ADDR + MAGIA_##slot##_SIZE - 1)

/* Local region: the same addresses in every tile */
#define REDMULE_BASE    ADDRMAP_BASE(LOCAL_REDMULE_CTRL)
#define REDMULE_END     ADDRMAP_END(LOCAL_REDMULE_CTRL)
#define IDMA_BASE       ADDRMAP_BASE(LOCAL_IDMA_CTRL)
#define IDMA_END        ADDRMAP_END(LOCAL_IDMA_CTRL)
#define FSYNC_BASE      ADDRMAP_BASE(LOCAL_FSYNC_CTRL)
#define FSYNC_END       ADDRMAP_END(LOCAL_FSYNC_CTRL)
#define EVENT_UNIT_BASE ADDRMAP_BASE(LOCAL_EU)
#define EVENT_UNIT_END  ADDRMAP_END(LOCAL_EU)
#define SPATZ_CTRL_BASE ADDRMAP_BASE(LOCAL_SPATZ_CTRL)
#define SPATZ_CTRL_END  ADDRMAP_END(LOCAL_SPATZ_CTRL)
/* PULP Cluster Control registers of the control core, bare-metal dispatch model */
#define PULP_CTRL_BASE        ADDRMAP_BASE(LOCAL_CLUSTER_CTRL)
#define PULP_FETCH_EN         (PULP_CTRL_BASE + 0x00)  /* R/W boot enable, sticky in the cores; every write resets READY */
#define PULP_BINARY           (PULP_CTRL_BASE + 0x04)  /* R/W boot address of all cluster cores */
#define PULP_DONE             (PULP_CTRL_BASE + 0x08)  /* W   core 0 signals completion, pulsing EU bit 12 on the CV32 */
#define PULP_TASKBIN          (PULP_CTRL_BASE + 0x0C)  /* R/W task function address, read by core 0 */
#define PULP_DATA             (PULP_CTRL_BASE + 0x10)  /* R/W task argument (a0) */
#define PULP_START            (PULP_CTRL_BASE + 0x14)  /* R/W CV32 rings core 0 (EU bit 13), core 0 writes 0 to ACK */
#define PULP_READY            (PULP_CTRL_BASE + 0x18)  /* R 1 once all cores booted, W each core posts 1 once armed */
#define PULP_RETURN           (PULP_CTRL_BASE + 0x1C)  /* R/W task exit code, written by core 0 before PULP_DONE */
#define PULP_RETURN_CRASHED_BIT (0x80000000u)  /* Set when core 0 trapped instead of returning */
#define PULP_CTRL_END         ADDRMAP_END(LOCAL_CLUSTER_CTRL)
#define PULP_CORE_COUNT       (8)
#define PULP_HARTID_BASE      (32)
// HCI arbiter control registers, one word for each arbiter
#define HCI_ARB_CTRL_BASE     ADDRMAP_BASE(LOCAL_HCI_CTRL)
#define HCI_ARB_CTRL          (HCI_ARB_CTRL_BASE + 0x00)  /* Wide-vs-narrow arbiter */
#define HCI_ARB_CTRL_TREE(n)  (HCI_ARB_CTRL_BASE + 0x04 + 4 * (n))  /* Wide tree node n, below */
#define HCI_ARB_TREE_DMA_OUT  (0)  /* DMA out read (high) vs out write */
#define HCI_ARB_TREE_DMA_IN   (1)  /* DMA in read (high) vs in write */
#define HCI_ARB_TREE_DMA      (2)  /* DMA out channels (high) vs in channels */
#define HCI_ARB_TREE_REDMULE  (3)  /* DMA (high) vs RedMulE, only with RedMulE */
#define HCI_ARB_CTRL_END      ADDRMAP_END(LOCAL_HCI_CTRL)
#define HCI_ARB_CTRL_DEFAULT  (0x00000000u)  /* Denominator 0: default ratio of magia_hci_interconnect */
#define HCI_ARB_INVERT_PRIO   (1u << 0)
#define HCI_ARB_PRIO_NUM(n)   (((n) & 0xFFu) << 8)
#define HCI_ARB_PRIO_DEN(n)   (((n) & 0xFFu) << 16)
#define COLL_CTRL_BASE  ADDRMAP_BASE(LOCAL_COLL_CTRL)
#define COLL_CTRL_END   ADDRMAP_END(LOCAL_COLL_CTRL)
#define CLUSTER_EU_DIRECT_BASE ADDRMAP_BASE(LOCAL_CLUSTER_EU_DIRECT)
#define CLUSTER_EU_DIRECT_END  ADDRMAP_END(LOCAL_CLUSTER_EU_DIRECT)
#define CLUSTER_EU_BASE        ADDRMAP_BASE(LOCAL_CLUSTER_EU)
#define CLUSTER_EU_END         ADDRMAP_END(LOCAL_CLUSTER_EU)
#define L1_LOCAL_BASE   ADDRMAP_BASE(LOCAL_L1)  /* Alias of the tile's own L1 */
#define STACK_START     ADDRMAP_BASE(LOCAL_STACK)
#define STACK_END       ADDRMAP_END(LOCAL_STACK)

/* Mesh window of tile n: every address below plus n * L1_TILE_OFFSET */
#define L1_BASE                 ADDRMAP_BASE(TILE_L1)
#define L1_TILE_OFFSET          (MAGIA_TILE_SIZE)
#define MAILBOX_BASE            ADDRMAP_BASE(TILE_MAILBOX)
#define MAILBOX_END             ADDRMAP_END(TILE_MAILBOX)
#define NARROW_COLL_PAGE_OFFSET (MAGIA_TILE_COLL_PAGE_BASE_ADDR - MAGIA_TILE_L1_BASE_ADDR)
#define NARROW_COLL_SIZE        (MAGIA_TILE_COLL_PAGE_SIZE)
/* Narrow collectives land in the top of the L1, L1_SIZE is what software can use below them */
#define NARROW_COLL_L1_OFFSET   (MAGIA_TILE_L1_SIZE - NARROW_COLL_SIZE)
#define L1_SIZE                 (NARROW_COLL_L1_OFFSET)

/* Software layout in the L2, linked by sw/kernel/link.ld */
#define L2_BASE         (0x8C000000)
#define TEST_END_ADDR   (0xCCFF0000)

#define DEFAULT_EXIT_CODE (0xDEFC)
#define PASS_EXIT_CODE    (0xAAAA)
#define FAIL_EXIT_CODE    (0xFFFF)

#define mmio64(x) (*(volatile uint64_t *)(x))
#define mmio32(x) (*(volatile uint32_t *)(x))
#define mmio16(x) (*(volatile uint16_t *)(x))
#define mmio8(x)  (*(volatile uint8_t  *)(x))

#define addr64(x) (*(uint64_t *)(&x))
#define addr32(x) (*(uint32_t *)(&x))
#define addr16(x) (*(uint16_t *)(&x))
#define addr8(x)  (*(uint8_t  *)(&x))

void wait_print(unsigned int cycles){
    for(int i = 0; i <= cycles; i++){
        printf("Waiting: [");
        for(int j = 0; j < i; j++)
            printf("+");
        for(int j = 0; j < cycles - i; j++)
            printf("-");
        printf("]\n");
    }
}

static inline void irq_en(volatile uint32_t index_oh){
    asm volatile("addi t0, %0, 0\n\t"
                 "csrrs zero, mie, t0"
                 ::"r"(index_oh));
}

static inline uint32_t irq_st(){
    uint32_t irq_status;
    asm volatile("csrr %0, mip"
                 :"=r"(irq_status):);
    return irq_status;
}

static inline void wait_nop(uint32_t nops){
    for (int i = 0; i < nops; i++) asm volatile("addi x0, x0, 0" ::);
}

static inline void sentinel_instr_id(){
    asm volatile("addi x0, x0, 0x404" ::);
}

static inline void sentinel_instr_ex(){
    asm volatile("addi x0, x0, 0x505" ::);
}

static inline void sentinel_start(){
    asm volatile("addi x0, x0, 0x5AA" ::);
}

static inline void sentinel_end(){
    asm volatile("addi x0, x0, 0x5FF" ::);
}

#endif /*MAGIA_TILE_UTILS_H*/
