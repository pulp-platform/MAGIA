#pragma once
#include <stdint.h>
#define OUT(x) (*(volatile uint32_t *)0x00300000 = (uint32_t)(x))
static int errors;
static inline void check(uint32_t id, uint32_t got, uint32_t exp) {
  if (got != exp) { errors++; OUT(0xE0000000 | id); OUT(got); OUT(exp); }
}
