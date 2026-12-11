#!/usr/bin/env python3
"""NumPy GEMM baseline matching vsl_gemm.v inputs exactly."""
import os
import time

import numpy as np


def main() -> None:
    label = os.environ.get("BENCH_LABEL", "numpy")
    print("impl,size,rep,ns,checksum")
    for n in (256, 512, 1024):
        i, j = np.indices((n, n), dtype=np.int64)
        a = ((i + j) % 7).astype(np.float64) * 0.01
        b = ((i * j) % 5).astype(np.float64) * 0.02
        weights = (i + j + 1).astype(np.float64)
        for _ in range(3):
            _ = a @ b
        for rep in range(30):
            t0 = time.perf_counter_ns()
            c = a @ b
            ns = time.perf_counter_ns() - t0
            checksum = float(np.sum(c * weights))
            print(f"{label},{n},{rep},{ns},{checksum:.6f}", flush=True)


if __name__ == "__main__":
    main()
