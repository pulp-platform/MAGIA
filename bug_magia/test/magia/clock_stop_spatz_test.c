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
 * Stops the clock of Spatz right after each task and starts it again: every task must run
 */

#include "magia_tile_utils.h"
#include "magia_utils.h"
#include "magia_spatz_utils.h"
#include "event_unit_utils.h"
#include "clock_stop_spatz_test_task_bin.h"

#define NUM_ROUNDS  16
#define TASK_CYCLES 20000

int main(void) {
  int errors = 0;

  eu_init();
  eu_enable_events(EU_SPATZ_DONE_MASK);
  spatz_init(SPATZ_BINARY_START);

  for (int round = 0; round < NUM_ROUNDS && errors == 0; round++) {
    spatz_set_func(HELLO_WORLD_SIMPLE_TASK);
    spatz_trigger_en_irq();
    // Not spatz_run_task(): with the clock lost it would wait for ever
    if (eu_wait_events_polling(EU_SPATZ_DONE_MASK, TASK_CYCLES) == 0) {
      printf("round %d: Spatz does not run any more\n", round);
      errors++;
    }
    // The stop falls on a different instruction after the end of the task
    wait_nop(2 * round);
    spatz_clk_dis();
    wait_nop(100);
    spatz_clk_en();
  }
  printf("errors %d\n", errors);
  return errors;
}
