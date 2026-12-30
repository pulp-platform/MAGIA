// A store to L1 held by the interconnect, then a store to a faster OBI target: both must be answered
#include "t.h"
static volatile uint32_t l1[4];
int main(void) {
  for (int i = 0; i < 100; i++) {
    l1[i & 3] = i;
    *(volatile uint32_t *)0x00300010 = i;
    check(i, l1[i & 3], i);
  }
  return errors;
}
