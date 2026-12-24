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
 * Runs on every cluster core the list of accesses prepared for it
 */

#include "addr_list_utils.h"
#include "cluster_utils.h"

static void run_list(void *lists) {
    addr_list_run((volatile addr_list_t *)lists + pi_core_id());
}

void addr_map_pulp_task(void *data) {
    pi_cl_team_fork(PULP_CORE_COUNT, run_list, data);
}
