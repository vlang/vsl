# VSL Benchmark Results

Consolidated Ryzen 9 5900X measurements from
[`benchmarks/cross_lang/RESULTS.md`](cross_lang/RESULTS.md),
[`benchmarks/README.md`](README.md), and [`benchmarks/vs_scipy/README.md`](vs_scipy/README.md).

## 1. Cross-Language CPU Suite (`benchmarks/cross_lang/RESULTS.md`)

Pinned single-core execution (`taskset -c 0`, `OPENBLAS_NUM_THREADS=1`, `OMP_NUM_THREADS=1`,
`VJOBS=1`) on AMD Ryzen 9 5900X (`Linux-7.3.8-arch1-1-x86_64`), VSL `v -prod` (AVX2+FMA runtime
dispatch), `NumPy 2.5.5`, and `GSL 2.9`:

| Workload | Size | VSL | NumPy 2.5.5 (reference BLAS) | GSL 2.9 |
|---|---|---|---|---|
| `dgemm` (`f64`) | `256x256` | `0.493 ms` (68.04 GF) | `4.416 ms` (7.60) | `4.636 ms` (7.24) |
| `dgemm` (`f64`) | `512x512` | `3.930 ms` (68.30 GF) | `34.575 ms` (7.76) | `36.789 ms` (7.30) |
| `dgemm` (`f64`) | `1024x1024` | `34.745 ms` (61.8 GF) | `285.97 ms` (7.51) | `295.55 ms` (7.27) |
> **BLAS provenance (added 2026-12-11, see #862):** the NumPy column above
> was measured against the distro NumPy linked to the **reference BLAS**
> (`cblas/lapack 3.12.0`, ~7 GFLOP/s), so it must not be read as a speedup
> over a tuned BLAS. Against the official wheel (OpenBLAS 0.3.34) at one
> thread, the same `dgemm` sizes measure 0.501 / 4.024 / 32.464 ms (67.01 /
> 66.71 / 66.15 GFLOP/s) — single-thread parity with VSL. Reproducible
> harness and raw per-repetition data: [`benchmarks/vs011/`](vs011/README.md).

| `dgesv` (`f64`) | `128x128` | `0.193 ms` | `0.300 ms` | `0.265 ms` |
| `dgesv` (`f64`) | `256x256` | `0.926 ms` | `1.754 ms` | `1.757 ms` |
| `dgesv` (`f64`) | `512x512` | `4.941 ms` | `13.726 ms` | `16.018 ms` |
| `CSR SpMV` | `10,000` | `0.0221 ms` | — | `0.0287 ms` |
| `CSR SpMV` | `100,000` | `0.2202 ms` | — | `0.2778 ms` |
| `CG (tol=1e-8)` | `10,000` | `9.698 ms` (187 iters) | — | `8.685 ms` (187 iters) |
| `CG (tol=1e-8)` | `100,000` | `410.976 ms` (752 iters) | — | `368.231 ms` (752 iters) |
| `solve_rk45` | Lotka-Volterra | `0.1244 ms` (2186 calls) | — | `0.0424 ms` (`rkf45`) |
| `exp` (`f64`) | `1,048,576` | `1.469 ms` (1.40 ns) | `3.499 ms` (3.34) | `6.012 ms` (5.73) |
| `log` (`f64`) | `1,048,576` | `1.624 ms` (1.55 ns) | `2.991 ms` (2.85) | `5.724 ms` (5.46) |

## 2. Portable AVX2+FMA `sgemm_f32` (`512x512`, `benchmarks/vs_scipy/README.md`)

Measured on AMD Ryzen 9 5900X, V `0.5.2` (`b3a25fb`), GCC `16.2.1 20260810`, portable
`-no-parallel -cc gcc -prod` (3 warmups, 31 iterations, median-of-medians):

| Backend | Threads | `512x512` Median | Checksum |
|---|---:|---:|---:|
| VSL `AVX2+FMA packed` | `1` (`VJOBS=1`) | `1.964 ms` | `32878720.566315` |
| SciPy `1.18.1` (`OpenBLAS`) | `1` (`OPENBLAS=1`) | `1.905 ms` | `32878720.585869` |
| VSL `AVX2+FMA packed` | `2` (`VJOBS=2`) | `1.609 ms` (best `1.397`) | `32878720.566315` |
| SciPy `1.18.1` (`OpenBLAS`) | `2` (`OPENBLAS=2`) | `0.987 ms` | `32878720.601921` |

## 3. Sparse Krylov & Preconditioners (`128`-row Tridiagonal, `benchmarks/README.md`)

Measured on AMD Ryzen 9 5900X, V `0.5.2` (`4a23b18ca9`), `VJOBS=1`, pure-V `-prod`:

| System | Solver | Iterations | Median (`us`) | Min (`us`) | Max (`us`) |
|---|---|---:|---:|---:|---:|
| SPD | CG | 86 | 270.261 | 196.000 | 312.670 |
| SPD | Jacobi-PCG | 12 | 41.048 | 35.567 | 53.100 |
| SPD | GMRES | 115 | 1587.857 | 1459.104 | 1676.244 |
| SPD | Right-Jacobi GMRES | 12 | 142.278 | 117.030 | 211.449 |
| SPD | BiCGSTAB | 65 | 486.177 | 440.000 | 494.563 |
| SPD | Right-Jacobi BiCGSTAB | 7 | 54.523 | 52.810 | 108.955 |
| Nonsymmetric | GMRES | 126 | 1487.468 | 1440.349 | 1539.085 |
| Nonsymmetric | Right-Jacobi GMRES | 14 | 132.009 | 129.965 | 138.582 |
| Nonsymmetric | BiCGSTAB | 59 | 389.325 | 346.133 | 397.631 |
| Nonsymmetric | Right-Jacobi BiCGSTAB | 7 | 47.470 | 46.347 | 55.224 |

## 4. Reproduce Locally

See [`benchmarks/README.md`](README.md) and [`benchmarks/run_matrix.py`](run_matrix.py) for full
methodology, CUDA pool baselines, and matched SciPy/NumPy scripts:

```sh
python3 benchmarks/run_matrix.py --list
python3 benchmarks/test_run_matrix.py
```
