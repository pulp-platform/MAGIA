#include "t.h"
#define F(v) ({ float f_; asm volatile("fmv.w.x %0,%1" : "=f"(f_) : "r"(v)); f_; })
int main(void) {
  static const float v[] = {0.0f, 0.5f, 0.75f, 1.0f, 1.5f, 2.0f, 2.5f, 3.0f, 4.0f, 5.0f, 6.0f, 7.0f, 100.0f, 101.0f, -1.0f, -3.0f};
  uint32_t r, f; asm volatile("frcsr %0" : "=r"(r)); OUT(r);
  for (int i = 0; i < 16; i++) { asm volatile("fcvt.w.s %0,%1" : "=r"(r) : "f"(v[i])); OUT(r); asm volatile("fcvt.w.s %0,%1,rtz" : "=r"(r) : "f"(v[i])); OUT(r);}
  OUT(0xaaaa);
  uint32_t o[8]; int vl; asm volatile("vsetvli %0,%1,e32,m1,ta,ma" : "=r"(vl) : "r"(8));
  asm volatile("vle32.v v1,(%0)\n vfcvt.x.f.v v2,v1\n vse32.v v2,(%1)" :: "r"(v), "r"(o) : "memory");
  asm volatile("fence"); for (volatile int i = 0; i < 50; i++);
  for (int i = 0; i < 8; i++) OUT(o[i]);
  return 0;
}
