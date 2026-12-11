#!/usr/bin/env python3
"""NumPy rFFT baseline matching vsl_fft.v inputs exactly.

Checksum convention (must match vsl_fft.v after unpacking the VSL
pocketfft packed layout): sum(Re_k * (k+1)) + sum(Im_k * (k+1))
over k = 0..N/2 of np.fft.rfft(x).
"""
import os
import time

import numpy as np


def main() -> None:
    label = os.environ.get("BENCH_LABEL", "numpy-fft")
    print("impl,size,rep,ns,checksum")
    for n in (1024, 4096, 16384, 65536, 262144, 1048576):
        x = (((np.arange(n, dtype=np.int64) * 37) % 11).astype(np.float64) * 0.01) - 0.05
        weights = (np.arange(n // 2 + 1, dtype=np.float64) + 1.0)
        for _ in range(3):
            _ = np.fft.rfft(np.array(x))
        for rep in range(30):
            buf = np.array(x)
            t0 = time.perf_counter_ns()
            spec = np.fft.rfft(buf)
            ns = time.perf_counter_ns() - t0
            checksum = float(np.sum(spec.real * weights) + np.sum(spec.imag * weights))
            print(f"{label},{n},{rep},{ns},{checksum:.6f}", flush=True)


if __name__ == "__main__":
    main()
