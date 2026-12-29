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
 * One access that the map forbids, chosen by ERR_CASE: the simulation must stop with a fatal error.
 * It only returns, with an error, when the access went through. Not in tests.yml, which expects a normal end.
 * Build one case with: FLAGS=-DERR_CASE=<n> make clean all test=addr_map_err_test
 */

#include "magia_utils.h"
#include "magia_coll_utils.h"
#include "idma_mm_utils.h"
#include "tile_ctrl_utils.h"

#ifndef ERR_CASE
#define ERR_CASE 0
#endif

#define READ(a)  {(a), 0}
#define WRITE(a) {(a), 1}

/* T is the own mesh window, R the one of the next tile */
#define T (L1_BASE + get_hartid()*L1_TILE_OFFSET)
#define R (L1_BASE + ((get_hartid() + 1) % NUM_HARTS)*L1_TILE_OFFSET)

typedef struct {
    uint32_t addr;
    uint32_t we;
} access_t;

static void dma(uint32_t l1_to_l2, uint32_t dst, uint32_t src) {
    idma_mm_conf_default_dir(l1_to_l2);
    idma_mm_set_addr_len_dir(l1_to_l2, dst, src, 64);
    idma_mm_set_2d_params_dir(l1_to_l2, 0, 0, 1);
    idma_mm_set_3d_params_dir(l1_to_l2, 0, 0, 1);
    uint32_t id = idma_mm_start_transfer_dir(l1_to_l2, 0);
    while (idma_mm_get_done_id_dir(l1_to_l2, 0) != id);
}

int main(void) {
    const access_t accesses[] = {
        /*  0 */ READ (STACK_END + 1),                         /* Reserved after the stack */
        /*  1 */ WRITE(IDMA_BASE - 4),                         /* Reserved before the control slots */
        /*  2 */ READ (IDMA_END + 1),
        /*  3 */ READ (HCI_ARB_CTRL_BASE - 4),
        /*  4 */ READ (HCI_ARB_CTRL_END + 1),
        /*  5 */ READ (HCI_ARB_CTRL_END - 3),                  /* In the slot, no register */
        /*  6 */ READ (PULP_CTRL_BASE - 4),
        /*  7 */ WRITE(PULP_RETURN + 4),                       /* In the slot, no register */
        /*  8 */ READ (PULP_CTRL_END + 1),
        /*  9 */ READ (SPATZ_CTRL_END - 3),                    /* In the slot, no register */
        /* 10 */ READ (SPATZ_CTRL_END + 1),
        /* 11 */ READ (REDMULE_END + 1),
        /* 12 */ READ (EVENT_UNIT_BASE - 4),
        /* 13 */ WRITE(COLL_CTRL_BASE + 8),                    /* In the slot, no register */
        /* 14 */ READ (COLL_CTRL_END + 1),
        /* 15 */ READ (FSYNC_END + 1),
        /* 16 */ READ (ADDRMAP_BASE(LOCAL_IOMMU)),
        /* 17 */ READ (ADDRMAP_END(LOCAL_SPATZ_BOOTROM) + 1),
        /* 18 */ READ (0x001FFFFC),                            /* End of the local region */
        /* 19 */ READ (0x00200000),
        /* 20 */ READ (L1_BASE - 4),
        /* 21 */ READ (L1_BASE + NUM_HARTS*L1_TILE_OFFSET),    /* First address after the mesh */
        /* 22 */ READ (MAGIA_L2_BASE_ADDR - 4),
        /* 23 */ READ (T + MAGIA_TILE_L1_SIZE),                /* Own stack in the mesh window */
        /* 24 */ WRITE(T + L1_TILE_OFFSET/2 - 4),
        /* 25 */ READ (R + MAGIA_TILE_L1_SIZE),                /* Stack of another tile */
        /* 26 */ WRITE(R + MAGIA_TILE_L1_SIZE),
        /* 27 */ READ (TILE_CTRL_REG(get_hartid(), TILE_EOC_OFFSET) + 4),  /* After the tile control */
        /* 28 */ READ (R + 0x00100018),
        /* 29 */ READ (T + 0x00110100),                        /* After the mailbox */
        /* 30 */ READ (R + 0x00110100),
        /* 31 */ READ (T + 0x00110088),                        /* In the mailbox, no register */
        /* 32 */ READ (T + NARROW_COLL_PAGE_OFFSET),           /* The page is write only */
        /* 33 */ READ (R + NARROW_COLL_PAGE_OFFSET),
        /* 34 */ WRITE(T + NARROW_COLL_PAGE_OFFSET),           /* No collective operation set */
        /* 35 */ WRITE(R + NARROW_COLL_PAGE_OFFSET),
        /* 36 */ WRITE(T + NARROW_COLL_PAGE_OFFSET + NARROW_COLL_SIZE),
        /* 37 */ READ (R + 0x00121028),                        /* After the print addresses of another tile */
        /* 38 */ READ (T + L1_TILE_OFFSET - 4),
        /* 39 */ READ (R + L1_TILE_OFFSET - 4),
        /* 40 */ READ (IDMA_BASE + 0xCC),                      /* In the slot, no register */
        /* 41 */ WRITE(IDMA_END - 3),
        /* 42 */ READ (FSYNC_BASE + 0x10),                     /* In the slot, no register */
        /* 43 */ WRITE(FSYNC_END - 3),
        /* 44 */ READ (0x10000000),                            /* ROM of the old map */
        /* 45 */ WRITE(T + 0x0011FFFC),                        /* Before the debug module */
        /* 46 */ READ (T + 0x00121028),                        /* After the print addresses */
        /* 47 */ WRITE(R + 0x00180000),
        /* 48 */ READ (R + 0x0011FFFC),                        /* Before the debug module of another tile */
    };
    const uint32_t num_accesses = sizeof(accesses)/sizeof(accesses[0]);

    if (ERR_CASE < num_accesses) {
        printf("Case %0d: %s 0x%8x\n", ERR_CASE, accesses[ERR_CASE].we ? "write" : "read", accesses[ERR_CASE].addr);
        set_collective_op(0);
        if (accesses[ERR_CASE].we) mmio32(accesses[ERR_CASE].addr) = 1;
        else                       (void)mmio32(accesses[ERR_CASE].addr);
    } else {
        printf("Case %0d: iDMA\n", ERR_CASE);
        switch (ERR_CASE - num_accesses) {
            case 0: dma(0, L1_LOCAL_BASE + 0x1000, R + MAGIA_TILE_L1_SIZE);       break;  /* Remote stack */
            case 1: dma(1, R + NARROW_COLL_PAGE_OFFSET, L1_LOCAL_BASE + 0x1000);  break;  /* Page from the wide NoC */
            case 2: dma(0, L1_LOCAL_BASE + 0x1000, MAGIA_L2_BASE_ADDR - 64);      break;
            case 3: dma(1, L2_BASE + 0x00800000, STACK_END + 1);                  break;  /* L1 side after the TCDM */
            case 4: dma(1, L2_BASE + 0x00800000, T + MAGIA_TILE_L1_SIZE);         break;  /* L1 side in the own stack */
            case 5: dma(0, R, L2_BASE + 0x00800000);                              break;  /* L1 side of another tile */
            case 6: dma(1, TILE_CTRL_REG((get_hartid() + 1) % NUM_HARTS, 0), L1_LOCAL_BASE + 0x1000); break;  /* Registers from the wide NoC */
            case 7:                                                                       /* L1 of a stopped tile */
                if (get_hartid() == 0) {
                    tile_stop(1);
                    (void)mmio32(L1_BASE + L1_TILE_OFFSET);
                } else {
                    while (1);
                }
                break;
        }
    }

    /* A posted write is answered after the store: the error has time to arrive */
    wait_nop(2000);
    printf("**ERROR**: the access did not stop the simulation\n");
    return 1;
}
