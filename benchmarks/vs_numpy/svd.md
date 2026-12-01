# Matched SVD comparison

Compares the pure-V `lapack64.dgesvd` (Householder bidiagonalization,
implicit QR for vectors, dqds for values-only) and `lapack64.dgesdd` (the same
bidiagonalization, divide and conquer `dbdsdc` for the bidiagonal SVD, `dormbr`
to apply the reflectors; values-only shares the dqds path) with
`numpy.linalg.svd` (OpenBLAS LAPACK `dgesdd`) on the same deterministic `n x n` fixtures
(splitmix64, seed `20261130`). Both sides verify the reconstruction error
before timing. The Jacobi column is the former one-sided Jacobi path behind
`la.rank`, which now calls the values-only `dgesvd` (so it tracks that column).

```sh
cd ~/.vmodules
v -prod -cc gcc -o /tmp/vsl-svd-bench ./vsl/benchmarks/vs_numpy/svd_bench.v
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 /tmp/vsl-svd-bench
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 python3 vsl/benchmarks/vs_numpy/svd_baseline.py
```

Results for `dgesvd` (2026-11-30, single thread, ms per call, lower is better):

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

## Divide and conquer: `dgesdd` (2026-12-01)

`lapack64.dgesdd` replaces the QR iteration on U and Vt (about 60% of the time
of `dgesvd` with vectors) by the divide and conquer of `dbdsdc` (`dlasd0`-`dlasd5`
with the secular equation solver `dlasd4`; subproblems of at most 25 rows use
`dbdsqr`). Single thread (`OPENBLAS_NUM_THREADS=1`), ms per call, ratio =
numpy / VSL (above 1 means VSL is faster):

| n | dgesvd U,S,Vt | dgesdd U,S,Vt | numpy U,S,Vt | ratio (dgesdd) | dgesdd values | numpy values | ratio |
|---|---|---|---|---|---|---|---|
| 16 | 0.0304 | 0.0255 | 0.0301 | 1.18x | 0.0111 | 0.0136 | 1.23x |
| 32 | 0.1216 | 0.1150 | 0.1030 | 0.90x | 0.0383 | 0.0393 | 1.03x |
| 64 | 0.7475 | 0.6433 | 0.6093 | 0.95x | 0.2280 | 0.1806 | 0.79x |
| 128 | 5.137 | 3.720 | 4.066 | 1.09x | 1.076 | 1.111 | 1.03x |
| 256 | 34.96 | 20.09 | 33.13 | 1.65x | 6.484 | 11.94 | 1.84x |
| 512 | 260.8 | 136.3 | 253.3 | 1.86x | 46.17 | 94.16 | 2.04x |

The values-only path of `dgesdd` is the same dqds code as `dgesvd` (as in
LAPACK, where `dbdsdc('N')` calls `dbdsqr`), so those columns differ only by
timing noise (n = 64 moves between 0.8x and 1.0x from run to run).
The bidiagonal SVD alone (random bidiagonal, vectors, ms): `dbdsdc` 0.32, 0.91,
2.6 and 11.8 versus `dbdsqr` 0.65, 4.5, 33 and 208 at n = 64, 128, 256, 512;
a leaf size of 25 (LAPACK's `smlsiz`) is within noise of the best value at every
size, so it is kept. What remains at n = 512 is the bidiagonalization itself
(about 40 ms, unblocked and memory bound) and the two `dormbr` applications.

`dgesdd` is at least as fast as `dgesvd` for every shape measured (U,S,Vt for
jobs `A` / `S`, ms, `dgesvd / dgesdd`): 256x64 1.12x / 1.25x, 64x256 1.16x / 1.28x,
512x128 1.46x / 1.37x, 128x512 1.45x / 1.36x, 200x180 1.56x / 1.58x, 100x100
1.20x, 48x48 1.17x, 24x24 0.99x and 8x8 1.00x; 1000x50 and 50x1000 are 1.01x
(dominated by the unblocked QR/LQ preconditioning). `la.matrix_svd` therefore
uses `dgesdd`.
