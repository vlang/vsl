#!/usr/bin/env python3
"""NumPy GEMV baseline matching vsl_gemv.v inputs exactly."""
import os
import time

import numpy as np


def main() -> None:
    label = os.environ.get("BENCH_LABEL", "numpy")
    print("impl,size,rep,ns,checksum")
    for n in (256, 512, 1024, 4096):
        i, j = np.indices((n, n), dtype=np.int64)
        a = ((i + j) % 7).astype(np.float64) * 0.01
        x = ((np.arange(n, dtype=np.int64)) % 5).astype(np.float64) * 0.02
        weights = (np.arange(n, dtype=np.float64) + 1.0)
        for _ in range(3):
            _ = a @ x
        for rep in range(30):
            t0 = time.perf_counter_ns()
            y = a @ x
            ns = time.perf_counter_ns() - t0
            checksum = float(np.sum(y * weights))
            print(f"{label},{n},{rep},{ns},{checksum:.6f}", flush=True)


if __name__ == "__main__":
    main()
