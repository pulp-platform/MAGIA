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
 * Every cluster core leaves a word for tile_ctrl_test, to show that it ran
 */

#include "cluster_utils.h"

static void mark(void *words) {
    ((volatile uint32_t *)words)[pi_core_id()] = 0xC0C0C000u | pi_core_id();
}

void tile_ctrl_pulp_task(void *data) {
    pi_cl_team_fork(PULP_CORE_COUNT, mark, data);
}
