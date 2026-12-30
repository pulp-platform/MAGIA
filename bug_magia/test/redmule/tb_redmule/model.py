# Copyright 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Author: Luca Balboni, Fondazione Chips-IT
"""Bit-true model of RedMulE: Z = (X op1 W) op2 Y in FP16, one rounding for each accumulation, n from 0 to N-1."""
import numpy as np

np.seterr(all="ignore")
OPS = ["matmul", "gemm", "addmax", "addmin", "mulmax", "mulmin", "maxmin", "minmax"]
FP8, FP16, FP8ALT = 0, 1, 2
FIELDS = {FP8: (5, 2), FP8ALT: (4, 3)}
QNAN = 0x7E00


def bits(v):
    """FP16 bits of a float array, every NaN as the canonical one of the FPU."""
    h = v.astype(np.float16)
    return np.where(np.isnan(h), np.uint16(QNAN), h.view(np.uint16)).astype(np.uint16)


def val(b):
    return b.astype(np.uint16).view(np.float16).astype(np.float64)


def fma(a, b, c):
    # A double holds the FP16 product exactly, and the sum up to a sticky part that cannot move the FP16 rounding
    return bits(val(a) * val(b) + val(c))


def minmax(a, b, is_max):
    na, nb = np.isnan(val(a)), np.isnan(val(b))
    smaller = (a < b) ^ (((a | b) >> 15) == 1)
    r = np.where(smaller, b, a) if is_max else np.where(smaller, a, b)
    r = np.where(nb, a, np.where(na, b, r))
    return np.where(na & nb, QNAN, r).astype(np.uint16)


def compute(op, x, w, y):
    """x (M, N), w (N, K), y (M, K) as FP16 bits."""
    name, (m, n), k = OPS[op], x.shape, w.shape[1]
    acc = np.zeros((m, k), np.uint16) if name == "matmul" else y.copy()
    for i in range(n):
        a, b = np.broadcast_arrays(x[:, i][:, None], w[i][None, :])
        if op < 2:
            acc = fma(a, b, acc)
            continue
        first = name[:3]
        s = bits(val(a) + val(b)) if first == "add" else bits(val(a) * val(b)) if first == "mul" else minmax(a, b, first == "max")
        acc = minmax(s, acc, name[3:] == "max")
    return acc


def widen(b, fmt):
    """FP8 bits to FP16 bits."""
    e, m = FIELDS[fmt]
    b = b.astype(np.int64)
    s, ex, ma = (b >> (e + m)) & 1, (b >> m) & (2**e - 1), b & (2**m - 1)
    bias = 2 ** (e - 1) - 1
    v = np.where(ex == 0, ma * 2.0 ** (1 - bias - m), (1 + ma / 2**m) * 2.0 ** (ex - bias))
    v = np.where(ex == 2**e - 1, np.where(ma == 0, np.inf, np.nan), v)
    return bits(np.where(s == 1, -v, v))


def narrow(b, fmt):
    """FP16 bits to FP8 bits, nearest even."""
    e, m = FIELDS[fmt]
    v, bias = val(b), 2 ** (e - 1) - 1
    s, a = np.signbit(v).astype(np.int64), np.abs(v)
    ex = np.clip(np.floor(np.log2(np.where((a == 0) | ~np.isfinite(a), 1, a))), 1 - bias, None)
    q = np.rint(np.where(np.isfinite(a), a, 0) / 2.0 ** (ex - m)).astype(np.int64)
    # A carry out of the mantissa moves into the exponent field by itself
    r = np.where(q < 2**m, q, ((ex + bias).astype(np.int64) << m) + q - 2**m)
    r = np.where((r >= (2**e - 1) << m) | np.isinf(v), (2**e - 1) << m, r)
    r = np.where(np.isnan(v), ((2**e - 1) << m) | 2 ** (m - 1), r + (s << (e + m)))
    return r.astype(np.uint8)
