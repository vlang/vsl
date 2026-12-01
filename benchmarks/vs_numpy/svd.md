# Matched SVD comparison

Compares the pure-V `lapack64.dgesvd` (Householder bidiagonalization + implicit
QR, unblocked, no SIMD) with `numpy.linalg.svd` (OpenBLAS LAPACK `dgesdd`) on the
same deterministic `n x n` fixtures (splitmix64, seed `20261130`). Both sides
verify the reconstruction error before timing. The Jacobi column is the
one-sided Jacobi path behind `la.rank` before it switched to `dgesvd`.

```sh
cd ~/.vmodules
v -prod -cc gcc -o /tmp/vsl-svd-bench ./vsl/benchmarks/vs_numpy/svd_bench.v
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 /tmp/vsl-svd-bench
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 python3 vsl/benchmarks/vs_numpy/svd_baseline.py
```

Results (2026-11-30, single thread, ms per call, lower is better):

| n | dgesvd U,S,Vt | numpy U,S,Vt | ratio (numpy/vsl) | dgesvd values | numpy values | ratio | Jacobi values+vectors |
|---|---|---|---|---|---|---|---|
| 16 | 0.0525 | 0.0293 | 0.56x | 0.0228 | 0.0142 | 0.62x | 0.0727 |
| 32 | 0.3196 | 0.1084 | 0.34x | 0.1168 | 0.0404 | 0.35x | 0.6046 |
| 64 | 2.4131 | 0.6271 | 0.26x | 0.7184 | 0.1877 | 0.26x | 5.5525 |
| 128 | 18.566 | 4.1945 | 0.23x | 4.8554 | 1.1561 | 0.24x | 42.893 |
| 256 | 132.30 | 34.245 | 0.26x | 33.409 | 13.457 | 0.40x | 480.04 |

A ratio below 1 means VSL is slower. NumPy uses divide-and-conquer (`dgesdd`),
blocked Level-3 BLAS and SIMD; the pure-V version is the unblocked `dgebd2` +
`dbdsqr` path. A blocked `dgebrd` (`dlabrd` + `dgemm`) is the next step.
