"""Matched NumPy baseline for benchmarks/vs_numpy/svd_bench.v.

The fixture generator is identical (splitmix64, seed 20261130, row-major fill
order) so both sides decompose exactly the same matrices.
"""

import time

import numpy as np

SEED = 20261130
MASK = (1 << 64) - 1
INCREMENT = 0x9E3779B97F4A7C15
SIZES = [16, 32, 64, 128, 256, 512]
REPS = {16: 400, 32: 100, 64: 20, 128: 5, 256: 2, 512: 1}


def next_u64(state):
    state = (state + INCREMENT) & MASK
    z = state
    z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK
    z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK
    return z ^ (z >> 31), state


def build(n):
    state = SEED
    a = np.empty((n, n), dtype=np.float64)
    for i in range(n):
        for j in range(n):
            value, state = next_u64(state)
            a[i, j] = (value >> 11) / 9007199254740992.0 * 2.0 - 1.0
    return a


def main():
    for n in SIZES:
        a = build(n)
        reps = REPS[n]
        u, s, vt = np.linalg.svd(a)
        err = float(np.max(np.abs((u * s) @ vt - a)))
        assert err < 1e-12, err
        np.linalg.svd(a)
        t0 = time.perf_counter_ns()
        for _ in range(reps):
            np.linalg.svd(a)
        all_ms = (time.perf_counter_ns() - t0) / 1e6 / reps
        np.linalg.svd(a, compute_uv=False)
        t0 = time.perf_counter_ns()
        for _ in range(reps):
            np.linalg.svd(a, compute_uv=False)
        val_ms = (time.perf_counter_ns() - t0) / 1e6 / reps
        print(f"n={n} reps={reps} numpy_all_ms={all_ms:.4f} numpy_values_ms={val_ms:.4f} recon_err={err:.2e}")


if __name__ == "__main__":
    main()
