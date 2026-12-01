"""Matched NumPy baseline for benchmarks/vs_numpy/eig_bench.v.

The fixture generator is identical (splitmix64, seed 20261130, row-major fill
order) so both sides decompose exactly the same matrices. Run with
OPENBLAS_NUM_THREADS=1 for a single-threaded comparison.
"""

import time

import numpy as np

SEED = 20261130
MASK = (1 << 64) - 1
INCREMENT = 0x9E3779B97F4A7C15
SIZES = [16, 32, 64, 128, 256]
REPS = {16: 400, 32: 100, 64: 30, 128: 6, 256: 3}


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


def timed(fn, reps):
    fn()
    t0 = time.perf_counter_ns()
    for _ in range(reps):
        fn()
    return (time.perf_counter_ns() - t0) / 1e6 / reps


def main():
    for n in SIZES:
        a = build(n)
        reps = REPS[n]
        w, v = np.linalg.eig(a)
        err = float(np.max(np.abs(a @ v - v * w)))
        assert err < 1e-11, err
        vec_ms = timed(lambda: np.linalg.eig(a), reps)
        val_ms = timed(lambda: np.linalg.eigvals(a), reps)
        print(f"n={n} reps={reps} numpy_eig_ms={vec_ms:.4f} numpy_eigvals_ms={val_ms:.4f} resid={err:.2e}")


if __name__ == "__main__":
    main()
