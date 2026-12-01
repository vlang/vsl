# Matched non-symmetric eigenproblem comparison

Compares the pure-V `lapack64.dgeev` (balancing, Householder Hessenberg
reduction, Francis double-shift QR, back-substitution eigenvectors) with
`numpy.linalg.eig` / `numpy.linalg.eigvals` (OpenBLAS LAPACK `dgeev`) on the
same deterministic `n x n` fixtures (splitmix64, seed `20261130`). Both sides
verify the residual `max|A v - v L|` before timing. VSL's "right vectors" column
computes eigenvalues and right eigenvectors (what `numpy.linalg.eig` returns);
"both" additionally computes the left eigenvectors.

```sh
cd ~/.vmodules
v -prod -cc gcc -o /tmp/vsl-eig-bench ./vsl/benchmarks/vs_numpy/eig_bench.v
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 /tmp/vsl-eig-bench
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 python3 vsl/benchmarks/vs_numpy/eig_baseline.py
```

Results (2026-11-30, single thread, ms per call, lower is better; the machine
was shared with other build lanes, so expect a few percent of noise):

| n | dgeev values+right | numpy eig | ratio (numpy/vsl) | dgeev values only | numpy eigvals | ratio | dgeev left+right |
|---|---|---|---|---|---|---|---|
| 16 | 0.0304 | 0.0426 | 1.40x | 0.0180 | 0.0267 | 1.48x | 0.0363 |
| 32 | 0.1519 | 0.1801 | 1.19x | 0.0788 | 0.1089 | 1.38x | 0.2080 |
| 64 | 1.0967 | 1.1215 | 1.02x | 0.6158 | 0.5842 | 0.95x | 1.3080 |
| 128 | 6.2981 | 7.5867 | 1.20x | 3.3654 | 4.1001 | 1.22x | 7.2099 |
| 256 | 60.521 | 70.427 | 1.16x | 30.123 | 35.083 | 1.16x | 65.168 |

A ratio above 1 means VSL is faster. Residuals are within a factor of 2 of
NumPy's (e.g. 2.6e-14 vs 1.8e-14 at n = 256).

Why this is competitive although no blocking is used: OpenBLAS' `dgeev` is
dominated by the unblocked `dlahqr`-style bulge chase for these sizes
(`dlaqr0` only takes over above n = 75 and its gains need larger n), and the
pure-V kernels use raw-pointer loops without bounds checks. The Hessenberg
reduction is the unblocked `dgehd2`; a blocked `dgehrd` (`dlahr2`) was not
implemented because the unblocked reduction is memory-bound but only a
fraction of the total at these sizes. For n well above 256 NumPy's
multishift QR with aggressive early deflation (`dlaqr0`, not implemented here)
is expected to win clearly.
