# Reproducible VSL vs NumPy benchmarks (GEMM, GEMV, real FFT)

This directory holds a small, checksum-verified cross-check harness for the
three operations most often quoted from VSL, plus the raw per-repetition data
of the run summarized below. It exists so that every number cited from it can
be regenerated, and so that BLAS provenance is explicit per column (see
issue #862).

## Method

- Host: AMD Ryzen 9 5900X, 15 GiB RAM, Linux. V 0.5.3 (`3937500f`),
  VSL `a522742b`. NumPy 2.5.5 in two builds (below).
- 3 warmups + **30 timed repetitions** per size; medians reported
  (IQR/min/max in the JSON summaries).
- Deterministic inputs identical across implementations; a weighted checksum
  is computed after every repetition and must match across implementations
  (GEMM/GEMV: exact to 6 decimals; FFT: relative difference ≤ 2.4e-14 after
  unpacking the VSL packed layout, whose format was verified against
  `np.fft.rfft` with an N=8 probe).
- VSL is built with `-prod` and run single-thread with **both**
  `taskset -c 0` and `VJOBS=1`. The second flag is essential:
  `blas.dgemm` parallelizes according to `runtime.nr_jobs()`, which in V
  ignores CPU affinity (it reports 24 even under `taskset -c 0`), so pinning
  with `taskset` alone oversubscribes one core and understates the kernel by
  ~2x. The first run of this harness made exactly that mistake; the data
  here is from the corrected run.
- NumPy baselines:
  - `numpy1t` / `numpy-default`: distro NumPy linked to the **reference
    BLAS** (`cblas/lapack 3.12.0`, ~7 GFLOP/s). Included only to make the
    strawman visible; it is not a competitor.
  - `numpy-wheel-1t` / `numpy-wheel-default`: official wheel
    `numpy==2.5.5` with **OpenBLAS 0.3.34**. `-1t` pins
    `OPENBLAS_NUM_THREADS=1` and core 0. This is the honest baseline.

## GEMM f64 (`la.Matrix *` vs `A @ B`)

Median of 30 reps. Raw data: `results/vsl.csv`, `results/numpy*.csv`;
summary: `results/results-summary.json`.

| Size | VSL (1 thread) | NumPy ref. BLAS 1t | NumPy OpenBLAS 1t | NumPy OpenBLAS default |
| --- | ---: | ---: | ---: | ---: |
| 256 | 0.501 ms · 66.99 GF | 4.453 ms · 7.54 GF | 0.501 ms · 67.01 GF | 0.204 ms · 164.69 GF |
| 512 | 4.042 ms · 66.42 GF | 37.173 ms · 7.22 GF | 4.024 ms · 66.71 GF | 0.980 ms · 273.99 GF |
| 1024 | 32.920 ms · 65.23 GF | 316.241 ms · 6.79 GF | 32.464 ms · 66.15 GF | 6.910 ms · 310.78 GF |

Reading: single-thread parity with OpenBLAS. The public operator delegates
to `blas.dgemm` (`AVX2+FMA packed`); a three-variant probe (operator with
allocation, preallocated `la.matrix_matrix_mul`, direct `blas.dgemm`) shows
no material difference, so there is no API-vs-kernel gap. Multithreaded
comparisons depend on thread counts per side (VSL also scales when `VJOBS`
is not pinned) and are not claimed here.

## GEMV f64 and real FFT f64

Raw data: `results/vsl-gemv.csv`, `results/vsl-fft.csv`,
`results/numpy-wheel-*-gemv.csv`, `results/numpy-fft.csv`; summary:
`results/results-summary-gemv-fft.json`. GEMV reports both GFLOP/s
(`2·N²/ns`) and GB/s (`8·(N²+2N)/ns`); GEMV is memory-bound, so GB/s is the
honest metric. FFT GFLOP/s uses `5·N·log2(N)/ns` on both sides.

| GEMV N | VSL `la` | VSL `blas.dgemv` | NumPy OpenBLAS 1t | NumPy OpenBLAS default |
| --- | ---: | ---: | ---: | ---: |
| 256 | 0.0072 ms · 73 GB/s | 0.0070 ms · 76 GB/s | 0.0069 ms · 76 GB/s | 0.0086 ms · 62 GB/s |
| 512 | 0.0286 ms · 74 GB/s | 0.0264 ms · 80 GB/s | 0.0256 ms · 82 GB/s | 0.0287 ms · 73 GB/s |
| 1024 | 0.1038 ms · 81 GB/s | 0.0993 ms · 85 GB/s | 0.0824 ms · 102 GB/s | 0.0545 ms · 154 GB/s |
| 4096 | 6.037 ms · 22.2 GB/s | 5.853 ms · 22.9 GB/s | 6.459 ms · 20.8 GB/s | 7.039 ms · 19.1 GB/s |

| FFT N | VSL | NumPy `rfft` |
| --- | ---: | ---: |
| 1024 | 0.0020 ms · 25.4 GF | 0.0071 ms · 7.2 GF |
| 4096 | 0.0100 ms · 24.7 GF | 0.0175 ms · 14.1 GF |
| 16384 | 0.0493 ms · 23.3 GF | 0.0646 ms · 17.8 GF |
| 65536 | 0.2026 ms · 25.9 GF | 0.5938 ms · 8.8 GF |
| 262144 | 0.9596 ms · 24.6 GF | 2.6255 ms · 9.0 GF |
| 1048576 | 4.818 ms · 21.8 GF | 10.423 ms · 10.1 GF |

Reading: GEMV is practical parity at one thread (VSL loses ~17% at 1024 in
cache, wins at 4096 where RAM dominates). At 256 the whole operation takes
~7 µs, so Python call overhead dominates the NumPy column; do not cite that
size. FFT is **not** a pure-kernel comparison: both sides are PocketFFT,
but `np.fft.rfft` allocates a fresh complex128 result per call and pays
Python overhead while VSL runs in place on an f64 buffer. The defensible
statement is that the VSL public API costs less end-to-end on this host, not
that its FFT kernel is faster.

## Reproducing

Commands are run from `~/.vmodules` per this repo's `AGENTS.md` (one V
process at a time, 2 GiB scope):

```bash
B=vsl/benchmarks/vs011
v -no-parallel -cc gcc -prod -o /tmp/vsl_gemm $B/vsl_gemm.v
v -no-parallel -cc gcc -prod -o /tmp/vsl_gemv $B/vsl_gemv.v
v -no-parallel -cc gcc -prod -o /tmp/vsl_fft  $B/vsl_fft.v
VJOBS=1 taskset -c 0 /tmp/vsl_gemm > /tmp/vsl.csv
VJOBS=1 taskset -c 0 /tmp/vsl_gemv > /tmp/vsl-gemv.csv
VJOBS=1 taskset -c 0 /tmp/vsl_fft  > /tmp/vsl-fft.csv
# NumPy wheel in a venv (python from that venv):
BENCH_LABEL=numpy-wheel-1t OPENBLAS_NUM_THREADS=1 taskset -c 0 python3 $B/numpy_gemm.py
BENCH_LABEL=numpy-wheel-1t OPENBLAS_NUM_THREADS=1 taskset -c 0 python3 $B/numpy_gemv.py
BENCH_LABEL=numpy-fft OMP_NUM_THREADS=1 taskset -c 0 python3 $B/numpy_fft.py
```

Checksums must agree across implementations before any timing is compared;
if they do not, the run is measuring different work.
