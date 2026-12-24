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
 * Mailbox of a tile: two 32-bit letters and a doorbell, reachable from every tile
 */

#ifndef MAILBOX_UTILS_H
#define MAILBOX_UTILS_H

#include "event_unit_utils.h"

#define MAILBOX_RCV_STAT_OFFSET (0x40)
#define MAILBOX_RCV_SET_OFFSET  (0x44)
#define MAILBOX_RCV_CLR_OFFSET  (0x48)
#define MAILBOX_RCV_EN_OFFSET   (0x4C)
#define MAILBOX_LETTER0_OFFSET  (0x80)
#define MAILBOX_LETTER1_OFFSET  (0x84)

#define MAILBOX_REG(id, off) (mmio32(MAILBOX_BASE + (id)*L1_TILE_OFFSET + (off)))

#define EU_MAILBOX_RCV_BIT  (30)
#define EU_MAILBOX_RCV_MASK (1u << EU_MAILBOX_RCV_BIT)

static inline void mailbox_init(uint32_t hartid) {
    MAILBOX_REG(hartid, MAILBOX_RCV_CLR_OFFSET) = 1;
    MAILBOX_REG(hartid, MAILBOX_RCV_EN_OFFSET)  = 1;
    eu_clear_events(EU_MAILBOX_RCV_MASK);
    eu_enable_events(EU_MAILBOX_RCV_MASK);
}

static inline void mailbox_send(uint32_t dst, uint32_t letter0, uint32_t letter1) {
    MAILBOX_REG(dst, MAILBOX_LETTER0_OFFSET) = letter0;
    MAILBOX_REG(dst, MAILBOX_LETTER1_OFFSET) = letter1;
    MAILBOX_REG(dst, MAILBOX_RCV_SET_OFFSET) = 1;
}

/* The interrupt is a level: it goes down before the event is cleared, or the Event Unit takes it again */
static inline void mailbox_wait(uint32_t hartid, uint32_t *letter0, uint32_t *letter1) {
    eu_wait_events(EU_MAILBOX_RCV_MASK, EU_WAIT_MODE_WFE, 0);
    *letter0 = MAILBOX_REG(hartid, MAILBOX_LETTER0_OFFSET);
    *letter1 = MAILBOX_REG(hartid, MAILBOX_LETTER1_OFFSET);
    MAILBOX_REG(hartid, MAILBOX_RCV_CLR_OFFSET) = 1;
    while (MAILBOX_REG(hartid, MAILBOX_RCV_STAT_OFFSET) != 0);
    eu_clear_events(EU_MAILBOX_RCV_MASK);
}

#endif /*MAILBOX_UTILS_H*/
