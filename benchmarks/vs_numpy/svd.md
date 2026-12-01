# Matched SVD comparison

Compares the pure-V `lapack64.dgesvd` (Householder bidiagonalization,
implicit QR for vectors, dqds for values-only) with `numpy.linalg.svd`
(OpenBLAS LAPACK `dgesdd`) on the same deterministic `n x n` fixtures
(splitmix64, seed `20261130`). Both sides verify the reconstruction error
before timing. The Jacobi column is the former one-sided Jacobi path behind
`la.rank`, which now calls the values-only `dgesvd` (so it tracks that column).

```sh
cd ~/.vmodules
v -prod -cc gcc -o /tmp/vsl-svd-bench ./vsl/benchmarks/vs_numpy/svd_bench.v
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 /tmp/vsl-svd-bench
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 python3 vsl/benchmarks/vs_numpy/svd_baseline.py
```

Results (2026-11-30, single thread, ms per call, lower is better):

| n | dgesvd U,S,Vt | numpy U,S,Vt | ratio (numpy/vsl) | dgesvd values | numpy values | ratio |
|---|---|---|---|---|---|---|
| 16 | 0.0272 | 0.0336 | 1.24x | 0.0110 | 0.0151 | 1.37x |
| 32 | 0.1259 | 0.1050 | 0.83x | 0.0381 | 0.0392 | 1.03x |
| 64 | 0.7568 | 0.6132 | 0.81x | 0.1869 | 0.1808 | 0.97x |
| 128 | 5.4638 | 4.1188 | 0.75x | 1.0918 | 1.1188 | 1.02x |
| 256 | 36.585 | 33.416 | 0.91x | 6.5681 | 12.032 | 1.83x |
| 512 | 287.25 | 250.31 | 0.87x | 54.628 | 93.431 | 1.71x |

A ratio below 1 means VSL is slower. Before this work (unblocked, indexed
loops, QR-only values) the ratios were 0.56x/0.34x/0.26x/0.23x/0.26x for the
full SVD and 0.62x/0.35x/0.26x/0.24x/0.40x for values at n = 16..256.

What moved the numbers: raw-pointer inner loops (the indexed loops paid a
bounds check per element) gave 3-5x on the reflector, rotation and gemv
kernels; dqds removed the QR iteration from the values-only path. The blocked
`dgebrd` (`dlabrd` + `gemm`) and blocked `dorgbr` are implemented and tested
but measured slower than the now memory-bound unblocked loops below roughly
n = 1000 (generating Q wins from about 512), so their crossovers are set
accordingly (`default_nx_brd`, `default_nx_orgq`, `default_nx_orgl`). The
remaining gap for vectors is the QR iteration on U and Vt (about half of the
time at n = 256); NumPy's divide-and-conquer avoids it.
