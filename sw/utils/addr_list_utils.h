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
 * List of accesses that a core runs on behalf of the control core, see addr_map_masters_test
 */

#ifndef ADDR_LIST_UTILS_H
#define ADDR_LIST_UTILS_H

#include <stdint.h>
#include "magia_tile_utils.h"

#define ADDR_LIST_MAX (16)

typedef enum {
    ADDR_LIST_RW,  /* Written, then read back after all the writes */
    ADDR_LIST_W,
    ADDR_LIST_R
} addr_list_kind_e;

typedef struct {
    uint32_t addr;
    uint32_t kind;
    uint32_t wdata;
    uint32_t rdata;
} addr_list_entry_t;

typedef struct {
    uint32_t          num;
    addr_list_entry_t entry[ADDR_LIST_MAX];
} addr_list_t;

static inline void addr_list_add(volatile addr_list_t *list, uint32_t addr, uint32_t kind, uint32_t wdata) {
    volatile addr_list_entry_t *entry = &list->entry[list->num];
    entry->addr  = addr;
    entry->kind  = kind;
    entry->wdata = wdata;
    entry->rdata = 0;
    list->num++;
}

static inline void addr_list_run(volatile addr_list_t *list) {
    for (uint32_t i = 0; i < list->num; i++)
        if (list->entry[i].kind != ADDR_LIST_R) mmio32(list->entry[i].addr) = list->entry[i].wdata;
    for (uint32_t i = 0; i < list->num; i++)
        if (list->entry[i].kind != ADDR_LIST_W) list->entry[i].rdata = mmio32(list->entry[i].addr);
}

#endif /*ADDR_LIST_UTILS_H*/
