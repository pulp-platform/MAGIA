// Copyright 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT.
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Author: Luca Balboni, Fondazione Chips-IT
//
// Stands for the tile support of the SDK, the parameters are at a fixed address
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
typedef _Float16 float16;
#define SPATZ_DATA 0x20000100
#define mmio32(a) (*(volatile uint32_t *)(a))
#define mmio16(a) (*(volatile uint16_t *)(a))
