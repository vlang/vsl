# VSL Benchmark Results

Consolidated Ryzen 9 5900X measurements from
[`benchmarks/cross_lang/RESULTS.md`](cross_lang/RESULTS.md),
[`benchmarks/README.md`](README.md), and [`benchmarks/vs_scipy/README.md`](vs_scipy/README.md).

## 1. Cross-Language CPU Suite (`benchmarks/cross_lang/RESULTS.md`)

Pinned single-core execution (`taskset -c 0`, `OPENBLAS_NUM_THREADS=1`, `OMP_NUM_THREADS=1`,
`VJOBS=1`) on AMD Ryzen 9 5900X (`Linux-7.3.8-arch1-1-x86_64`), VSL `v -prod` (AVX2+FMA runtime
dispatch), `NumPy 2.5.5`, and `GSL 2.9`:

| Workload | Size | VSL | NumPy 2.5.5 (OpenBLAS wheel) | GSL 2.9 |
|---|---|---|---|---|
| `dgemm` (`f64`) | `256x256` | `0.542 ms` (61.96 GF) | `0.495 ms` (67.80) | `4.418 ms` (7.59) |
| `dgemm` (`f64`) | `512x512` | `3.991 ms` (67.26 GF) | `4.035 ms` (66.53) | `36.014 ms` (7.45) |
| `dgemm` (`f64`) | `1024x1024` | `31.852 ms` (67.42 GF) | `33.243 ms` (64.60) | `293.288 ms` (7.32) |
> **BLAS provenance (#862, #864):** this table was re-measured end-to-end
> with the official NumPy wheel (OpenBLAS 0.3.34, one thread). The
> previously published NumPy column used the distro reference BLAS
> (~7 GFLOP/s) and is retired. With a tuned BLAS, NumPy **beats** VSL
> `dgesv` below (0.076 vs 0.190 ms at 128) — the old table hid that.
> GEMM harness with raw data: [`benchmarks/vs011/`](vs011/README.md).

| `dgesv` (`f64`) | `128x128` | `0.190 ms` | `0.076 ms` | `0.214 ms` |
| `dgesv` (`f64`) | `256x256` | `0.900 ms` | `0.409 ms` | `1.766 ms` |
| `dgesv` (`f64`) | `512x512` | `4.850 ms` | `2.802 ms` | `15.004 ms` |
| `CSR SpMV` | `10,000` | `0.0219 ms` | — | `0.0306 ms` |
| `CSR SpMV` | `100,000` | `0.2165 ms` | — | `0.2879 ms` |
| `CG (tol=1e-8)` | `10,000` | `9.630 ms` (187 iters) | — | `8.910 ms` (187 iters) |
| `CG (tol=1e-8)` | `100,000` | `401.012 ms` (752 iters) | — | `360.854 ms` (752 iters) |
| `solve_rk45` | Lotka-Volterra | `0.0841 ms` (2186 calls) | — | `0.0336 ms` (`rkf45`) |
| `exp` (`f64`) | `1,048,576` | `1.397 ms` (1.33 ns) | `3.391 ms` (3.23) | `5.986 ms` (5.71) |
| `log` (`f64`) | `1,048,576` | `1.565 ms` (1.49 ns) | `2.819 ms` (2.69) | `5.718 ms` (5.45) |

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
