"""Matched NumPy baseline for benchmarks/vs_numpy/linear_fit_bench.v.

The fixture generator is deliberately identical (splitmix64 and the same
coefficient rule) so both implementations fit exactly the same samples.
Thread counts are pinned by the caller; see benchmarks/vs_numpy/linear_fit.md.
"""

import sys
import time

import numpy as np

SEED = 20261129
SAMPLES = 512
FEATURES = 8
REPETITIONS = 20
WARMUPS = 3
MASK = (1 << 64) - 1
INCREMENT = 0x9E3779B97F4A7C15


def next_u64(state):
    state = (state + INCREMENT) & MASK
    z = state
    z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK
    z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK
    return z ^ (z >> 31), state


def build_fixture():
    state = SEED
    x = np.empty((SAMPLES, FEATURES), dtype=np.float64)
    y = np.empty(SAMPLES, dtype=np.float64)
    for i in range(SAMPLES):
        for j in range(FEATURES):
            value, state = next_u64(state)
            x[i, j] = (value >> 11) / 9007199254740992.0 * 2.0 - 1.0
        y[i] = 1.25 + sum(x[i, j] * (float(j % 5) - 2.0) for j in range(FEATURES))
    return x, y


def main():
    setup_start = time.perf_counter_ns()
    x, y = build_fixture()
    # LinReg fits its own bias, so the baseline needs an explicit ones column.
    design = np.column_stack([np.ones(SAMPLES), x])
    setup_ms = (time.perf_counter_ns() - setup_start) / 1e6
    coefficients, *_ = np.linalg.lstsq(design, y, rcond=None)
    theta = coefficients[1:]
    mse = float(np.mean((design @ coefficients - y) ** 2))
    if mse > 1e-18:
        print(f"fixture verification failed: mse={mse:.3e}")
        return 1

    for _ in range(WARMUPS):
        np.linalg.lstsq(design, y, rcond=None)
    # Only the solve is timed: fixture/design setup and warmups are excluded.
    start = time.perf_counter_ns()
    for _ in range(REPETITIONS):
        np.linalg.lstsq(design, y, rcond=None)
    elapsed_ms = (time.perf_counter_ns() - start) / 1e6

    print(f"implementation=numpy.linalg.lstsq")
    print(f"numpy_version={np.__version__}")
    print(f"python_version={sys.version.split()[0]}")
    print(f"backend=native-BLAS-via-numpy")
    print(f"fixture_seed={SEED}")
    print(f"shape={SAMPLES}x{FEATURES}")
    print(f"warmups={WARMUPS}")
    print(f"repetitions={REPETITIONS}")
    print(f"setup_ms={setup_ms:.6f}")
    print(f"verification_mse={mse:.3e}")
    print(f"mean_fit_ms={elapsed_ms / REPETITIONS:.6f}")
    print(f"theta={theta.tolist()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
