"""NumPy reference for the CUDA benchmark cases (benchmarks/cuda_matrix_bench.v).

Usage: cuda_baseline.py

Same deterministic inputs, shapes and checksum as the V program:
* GEMM f64 ``C = A @ B`` with ``a[i,j] = ((i+j) % 7) * 0.01`` and ``b[i,j] = ((i*j) % 5) * 0.02``.
* LayerNorm over the last axis with eps 1e-5, biased variance, row statistics in float64.
Both are host-CPU measurements (``device=cpu``); NumPy uses whatever BLAS it was built with, and
thread counts are pinned by the caller (OPENBLAS_NUM_THREADS / OMP_NUM_THREADS).
"""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from bench_records import emit, peak_rss_kib, skipped, stats_fields, timed  # noqa: E402

GEMM_SIZES = (256, 512, 1024)
LAYERNORM_SHAPES = ((4096, 768), (16384, 1024))
EPS = 1e-5


def checksum(np, values):
    flat = np.asarray(values, dtype=np.float64).ravel()
    return float((flat * (np.arange(flat.size) % 13 + 1)).sum())


def main() -> int:
    quick = sys.argv[1:] == ["--quick"]
    sizes = GEMM_SIZES[:2] if quick else GEMM_SIZES
    shapes = LAYERNORM_SHAPES[:1] if quick else LAYERNORM_SHAPES
    try:
        import numpy as np
    except ImportError as error:
        reason = f"numpy missing: {error}"
        for n in sizes:
            emit(skipped("cuda", f"gemm_f64_{n}", "numpy", reason))
        for rows, cols in shapes:
            for dtype in ("f64", "f32"):
                emit(skipped("cuda", f"layernorm_{dtype}_{rows}x{cols}", "numpy", reason))
        return 0

    common = {"suite": "cuda", "impl": "numpy", "status": "ok", "device": "cpu",
              "backend": "numpy", "numpy_version": np.__version__, "threads": "pinned by caller"}
    for n in sizes:
        i, j = np.indices((n, n), dtype=np.int64)
        a = ((i + j) % 7).astype(np.float64) * 0.01
        b = ((i * j) % 5).astype(np.float64) * 0.02
        c = a @ b
        samples = timed(lambda: a @ b, 5 if n < 1024 else 3, 1)
        rec = dict(common, case=f"gemm_f64_{n}", op="gemm", dtype="f64", shape=f"{n}x{n}x{n}",
                   checksum=checksum(np, c), check_checksum=[checksum(np, c)],
                   gflops=2.0 * n ** 3 / (stats_fields(samples)["median_ms"] * 1e6),
                   peak_rss_kib=peak_rss_kib())
        rec.update(stats_fields(samples))
        emit(rec)
    for rows, cols in shapes:
        r_idx = np.arange(rows, dtype=np.int64)[:, None]
        c_idx = np.arange(cols, dtype=np.int64)[None, :]
        x64 = ((r_idx * 31 + c_idx * 17) % 101).astype(np.float64) / 50.0 - 1.0 + (r_idx % 5) * 0.25
        g64 = 0.5 + (np.arange(cols) % 7) * 0.1
        b64 = (np.arange(cols) % 3) * 0.05 - 0.05
        for dtype, np_dtype in (("f64", np.float64), ("f32", np.float32)):
            x, gamma, beta = x64.astype(np_dtype), g64.astype(np_dtype), b64.astype(np_dtype)

            def layernorm(x=x, gamma=gamma, beta=beta):
                mean = x.mean(axis=1, dtype=np.float64, keepdims=True)
                centered = x.astype(np.float64) - mean
                var = (centered * centered).mean(axis=1, keepdims=True)
                inv = 1.0 / np.sqrt(var + EPS)
                return ((centered * inv) * gamma + beta).astype(np_dtype)

            y = layernorm()
            samples = timed(layernorm, 5, 1)
            rec = dict(common, case=f"layernorm_{dtype}_{rows}x{cols}", op="layernorm", dtype=dtype,
                       shape=f"{rows}x{cols}", checksum=checksum(np, y),
                       check_checksum=[checksum(np, y)], peak_rss_kib=peak_rss_kib())
            rec.update(stats_fields(samples))
            emit(rec)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
