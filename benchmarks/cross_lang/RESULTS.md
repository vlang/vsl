# Cross-Language Benchmark Results (VSL vs NumPy vs GSL)

Pinned single-core execution (`taskset -c 0`, `OPENBLAS_NUM_THREADS=1`,
`OMP_NUM_THREADS=1`, `VJOBS=1`).

- **CPU**: `AMD Ryzen 9 5900X 12-Core Processor`
- **OS**: `Linux-7.3.8-arch1-1-x86_64-with-glibc2.44`
- **NumPy**: `2.5.5`
- **GSL**: `2.9`
- **VSL build**: `v -prod` (AVX2+FMA runtime dispatch)

## 1. Dense Matrix Multiply (`dgemm`, `f64`)

| Size | VSL (ms / GFLOPS) | NumPy, reference BLAS (ms / GFLOPS) | GSL CBLAS (ms / GFLOPS) |
|------|-------------------|---------------------|-------------------------|
| `256x256` | `0.493 ms` (68.04) | `4.416 ms` (7.60) | `4.636 ms` (7.24) |
| `512x512` | `3.930 ms` (68.30) | `34.575 ms` (7.76) | `36.789 ms` (7.30) |
| `1024x1024` | `34.745 ms` (61.81) | `285.971 ms` (7.51) | `295.550 ms` (7.27) |
> **BLAS provenance (added 2026-12-11, see #862):** the NumPy column above
> was measured against the distro NumPy linked to the **reference BLAS**
> (`cblas/lapack 3.12.0`, ~7 GFLOP/s), so it must not be read as a speedup
> over a tuned BLAS. Against the official wheel (OpenBLAS 0.3.34) at one
> thread, the same `dgemm` sizes measure 0.501 / 4.024 / 32.464 ms (67.01 /
> 66.71 / 66.15 GFLOP/s) — single-thread parity with VSL. Reproducible
> harness and raw per-repetition data: [`benchmarks/vs011/`](../vs011/README.md).


## 2. Linear System Solve (`dgesv`, `f64`)

| Size | VSL `dgesv` (ms) | NumPy `linalg.solve` (ms) | GSL `LU_decomp+solve` (ms) |
|------|------------------|---------------------------|----------------------------|
| `128x128` | `0.193 ms` | `0.300 ms` | `0.265 ms` |
| `256x256` | `0.926 ms` | `1.754 ms` | `1.757 ms` |
| `512x512` | `4.941 ms` | `13.726 ms` | `16.018 ms` |

## 3. Sparse 2D Laplacian (`CSR SpMV` & `CG`, `f64`)

| Operation | N | VSL (ms) | GSL (ms) | Notes |
|-----------|---|----------|----------|-------|
| `CSR SpMV` | `10000` | `0.0221 ms` | `0.0287 ms` | nnz=49600 |
| `CG (tol=1e-8)` | `10000` | `9.698 ms` | `8.685 ms` | VSL iters=187, GSL iters=187 |
| `CSR SpMV` | `100000` | `0.2202 ms` | `0.2778 ms` | nnz=498600 |
| `CG (tol=1e-8)` | `100000` | `410.976 ms` | `368.231 ms` | VSL iters=752, GSL iters=752 |

## 4. Adaptive ODE Integration (Lotka-Volterra, `t in [0, 10]`, `rtol=1e-8`, `atol=1e-10`)

| Solver | Median (ms) | Function Calls | Final State |
|--------|-------------|----------------|-------------|
| VSL `solve_rk45` (DOPRI5) | `0.1244 ms` | `2186` | `(0.287213, 0.449777)` |
| VSL `solve_rk23` (BS23) | `1.4072 ms` | `23508` | `(0.287213, 0.449778)` |
| GSL `rkf45` | `0.0424 ms` | `2497` | `(0.287213, 0.449777)` |

## 5. Vectorized Math (`float64`, `N = 1,048,576`)

| Function | VSL AVX2 (ms / ns/elem) | NumPy (ms / ns/elem) | GSL `gsl_sf_*` (ms / ns/elem) |
|----------|-------------------------|----------------------|-------------------------------|
| `exp` | `1.469 ms` (1.40) | `3.499 ms` (3.34) | `6.012 ms` (5.73) |
| `log` | `1.624 ms` (1.55) | `2.991 ms` (2.85) | `5.724 ms` (5.46) |
