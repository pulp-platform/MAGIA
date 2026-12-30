// Scalar half precision instructions, the result must not depend on the upper half of the register
#include "t.h"
#define F(v) ({ float f_; asm volatile("fmv.w.x %0,%1" : "=f"(f_) : "r"(v)); f_; })
#define CMP(op, a, b) ({ uint32_t r_; asm volatile(op " %0,%1,%2" : "=r"(r_) : "f"(F(a)), "f"(F(b))); r_; })
#define UN(op, a) ({ uint32_t r_; asm volatile(op " %0,%1" : "=r"(r_) : "f"(F(a))); r_; })
#define FI(op, a) ({ uint32_t r_; float f_; asm volatile(op " %0,%2\n fmv.x.w %1,%0" : "=&f"(f_), "=r"(r_) : "r"(a)); r_; })
#define FF(op, a) ({ uint32_t r_; float f_; asm volatile(op " %0,%2\n fmv.x.w %1,%0" : "=&f"(f_), "=r"(r_) : "f"(F(a))); r_; })
#define FFF(op, a, b) ({ uint32_t r_; float f_; asm volatile(op " %0,%2,%3\n fmv.x.w %1,%0" : "=&f"(f_), "=r"(r_) : "f"(F(a)), "f"(F(b))); r_; })
int main(void) {
  check(1, CMP("feq.h", 0xffff3c00, 0xffff0000), 0);
  check(2, CMP("feq.h", 0xffff3c00, 0xffff3c00), 1);
  check(3, CMP("flt.h", 0xffff0000, 0xffff3c00), 1);
  check(4, CMP("fle.h", 0xffff3c00, 0xffff0000), 0);
  check(5, CMP("fle.h", 0xffff0000, 0xffff3c00), 1);
  check(6, UN("fclass.h", 0xffff3c00), 1 << 6);
  check(7, UN("fcvt.w.h", 0xffff4200), 3);
  check(8, UN("fcvt.w.h", 0xffffc200), -3);
  check(9, UN("fcvt.w.h", 0xffff7bff), 65504);
  check(10, UN("fcvt.wu.h", 0xffff7bff), 65504);
  check(11, UN("fmv.x.h", 0xffffc200), 0xffffc200);
  check(12, UN("fmv.x.h", 0xffff4200), 0x00004200);
  check(13, FI("fcvt.h.w", 3) & 0xffff, 0x4200);
  check(14, FI("fcvt.h.w", 40000) & 0xffff, 0x78e2);
  check(15, FI("fcvt.h.wu", 65504) & 0xffff, 0x7bff);
  check(16, FI("fcvt.h.w", -40000) & 0xffff, 0xf8e2);
  check(17, FI("fmv.h.x", 0x3c00), 0xffff3c00);
  check(18, FFF("fadd.h", 0xffff3c00, 0xffff3c00), 0xffff4000);
  check(19, FF("fcvt.h.s", 0x3f800000), 0xffff3c00);
  check(20, FF("fcvt.s.h", 0xffff3c00), 0x3f800000);
  check(21, FFF("fmin.h", 0xffff3c00, 0xffff4000) & 0xffff, 0x3c00);
  check(22, FFF("fsgnjn.h", 0xffff3c00, 0xffff3c00), 0xffffbc00);
  check(23, CMP("feq.s", 0x3f800000, 0x3f800000), 1);
  check(24, UN("fcvt.w.s", 0xc0400000), -3);
  check(25, UN("fclass.s", 0x3f800000), 1 << 6);
  // Values loaded and moved as the compiler does, the gemm test compares alpha with 0.0 like this
  static volatile uint16_t m[2] = {0};
  m[0] = 0x3c00;
  float a_, z_; uint32_t r;
  asm volatile("flh %0,0(%2)\n fmv.h.x %1,zero\n" : "=f"(a_), "=f"(z_) : "r"(m));
  asm volatile("feq.h %0,%1,%2" : "=r"(r) : "f"(a_), "f"(z_)); check(26, r, 0);
  asm volatile("fmv.x.w %0,%1" : "=r"(r) : "f"(a_)); check(27, r, 0xffff3c00);
  check(28, FF("fcvt.s.h", 0xffff0000), 0);
  check(29, FF("fcvt.s.h", 0xffff8001), 0xb3800000);
  check(30, FF("fcvt.s.h", 0xffff7c00), 0x7f800000);
  check(31, FF("fcvt.s.h", 0xffff03ff), 0x387fc000);
  check(32, UN("fcvt.w.h", 0xffffbe00), -2);
  asm volatile("fcvt.w.h %0,%1,rtz" : "=r"(r) : "f"(F(0xffffbe00))); check(33, r, -1);
  asm volatile("fsrmi 2"); check(34, UN("fcvt.w.s", 0xbfa00000), -2); asm volatile("fsrmi 0");
  asm volatile("vsetivli zero,4,e16,m1,ta,ma\n vmv.v.x v1,%1\n vfmv.f.s ft0,v1\n fmv.x.w %0,ft0" : "=r"(r) : "r"(0x3c00) : "ft0"); check(35, r, 0xffff3c00);
  asm volatile("vmv.v.x v1,%1\n vmv.x.s %0,v1" : "=r"(r) : "r"(0xbc00)); check(36, r, 0xffffbc00);
  return errors;
}
