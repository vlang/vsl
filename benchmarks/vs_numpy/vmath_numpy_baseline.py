#!/usr/bin/env python3
"""NumPy single-thread baseline for vmath_bench.v (same inputs, best of 30)."""

import time

import numpy as np

N = 1_048_576
REPS = 30


def best_ms(fn):
    for _ in range(3):
        fn()
    best = float("inf")
    for _ in range(REPS):
        started = time.perf_counter_ns()
        fn()
        best = min(best, time.perf_counter_ns() - started)
    return best / 1e6


def main():
    print(f"numpy {np.__version__}")
    t = np.arange(N, dtype=np.float64) / N
    xs = -8.0 + 16.0 * t
    pos = 0.001 + 1000.0 * t
    for dtype in (np.float64, np.float32):
        x = xs.astype(dtype)
        p = pos.astype(dtype)
        out = np.empty(N, dtype=dtype)
        cases = [
            ("exp", lambda: np.exp(x, out=out)),
            ("expm1", lambda: np.expm1(x, out=out)),
            ("log", lambda: np.log(p, out=out)),
            ("log1p", lambda: np.log1p(p, out=out)),
            ("tanh", lambda: np.tanh(x, out=out)),
        ]
        for name, fn in cases:
            ms = best_ms(fn)
            print(f"numpy {name} {np.dtype(dtype).name:8} | {ms:7.3f} ms ({ms * 1e6 / N:5.2f} ns/elem)")


if __name__ == "__main__":
    main()
