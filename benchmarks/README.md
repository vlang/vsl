# VSL Performance Benchmarks

This directory contains comprehensive performance benchmarks for VSL's pure V BLAS
and LAPACK implementations.

## Overview

The benchmark suite demonstrates the performance characteristics of VSL's pure V
implementations compared to C backends (OpenBLAS/LAPACKE). All benchmarks use V's
monotonic nanosecond clock through `util/benchmark_utils.v`. The read-only BLAS
Level 1 operations are measured in 100-call batches to reduce clock-resolution
noise; their reported times include the loop and checksum accumulation, and the
checksums keep computed results observable. Mutating operations retain individual
timing samples with setup outside the timed region.

## Matched library comparisons

[`vs_numpy/linear_fit_bench.v`](vs_numpy/linear_fit_bench.v) and its
[Python baseline](vs_numpy/linear_fit_baseline.py) share a seeded fixture and
verify fitted coefficients before timing. See the
[comparison guide](vs_numpy/linear_fit.md) for methodology, local numbers, and
explicitly skipped competitors.

## Benchmark matrix (`run_matrix.py`)

[`run_matrix.py`](run_matrix.py) is the single entry point that builds, runs, pairs and
reports the benchmarks below. It compiles every V program with
`-no-parallel -cc gcc -prod` **before** timing, runs the binary separately, and writes one
JSON file (`schema_version` 3) plus a Markdown table. Performance never fails the run; only
a case whose outputs disagree beyond the benchmark's declared tolerance does (exit status 1,
`--no-fail-on-mismatch` to override), and that case reports no ratio.

```sh
python3 benchmarks/run_matrix.py --list
python3 benchmarks/run_matrix.py --suite cuda --suite ml --json-out matrix.json --md-out matrix.md
python3 benchmarks/run_matrix.py --quick           # smaller CUDA sizes
python3 benchmarks/test_run_matrix.py              # parsing / pairing / skip tests
```

From `~/.vmodules` with a serialized V wrapper (as in the commands above), use
`--v-cmd "<wrapper> v" --v-src-root ./vsl/benchmarks`. `--march-native` adds
`-cflags -march=native` and is recorded in `environment`. Reference libraries run with
`OPENBLAS_NUM_THREADS`, `OMP_NUM_THREADS` and `MKL_NUM_THREADS` pinned (`--threads`, default 1).

| Suite | VSL program | References | Notes |
| --- | --- | --- | --- |
| `blas` | `blas_bench.v` | none | existing suite, VSL only |
| `matmul`, `gemv`, `conv2d` | `vs_numpy/*_bench.v` | NumPy (`numpy_baseline.py`) | existing suites |
| `lapack` | `vs_scipy/lapack_bench.v` | SciPy | existing suite |
| `fft` | `fft_bench.v` | NumPy | existing suite |
| `cuda` | `cuda_matrix_bench.v` (`-d cuda`) | NumPy (`vs_numpy/cuda_baseline.py`), VSL CPU backend | #528 |
| `ml` | `vs_sklearn/ml_bench.v` | scikit-learn (`vs_sklearn/sklearn_baseline.py`) | #529 |
| `special` | `vs_gsl/special_bench.v` | GSL (`gsl_special_bench.c`), SciPy (`vs_gsl/scipy_baseline.py`) | #529 |
| `ode` | `vs_gsl/ode_bench.v` | GSL (`gsl_ode_bench.c`), SciPy | #529 |

Programs print machine-readable lines `VSLBENCH {json}` (helpers in
[`util/record.v`](util/record.v) and [`bench_records.py`](bench_records.py)); the existing
suites keep their text output and are parsed. A missing GPU, CUDA headers, GSL, SciPy or
scikit-learn yields an explicit `skipped` record with a reason, never a number.

### Pinned competitor versions and CI

Reference libraries are pinned in [`requirements-bench.txt`](requirements-bench.txt)
(`python3 -m pip install -r benchmarks/requirements-bench.txt`). CI runs the CPU suites via
`.github/workflows/benchmark-matrix.yml` (manual and weekly) and the CUDA suite via
`.github/workflows/benchmark-gpu.yml` on a self-hosted runner, see
[`docs/SELF_HOSTED_GPU_RUNNER.md`](../docs/SELF_HOSTED_GPU_RUNNER.md).

### Result schema

`environment` records OS, CPU, V version and flags, C compiler, pinned thread count, GPU
(name, driver, memory, nvcc), GSL version and the NumPy/SciPy/scikit-learn versions seen by the
baselines. Each `benchmarks[]` entry has `benchmark`, `unit`, `baseline` and `results[]`, the same
shape as the VTL matrix (`vtl/benchmarks/vs_numpy/check_matmul_perf.py`). A result carries
`case`, `shape`, `dtype`, `device`, `backend`, `status` (`pass`, `fail`, `skipped`),
`skip_reason`, `correctness_status`, `max_abs_error`, `<impl>_median_ms`, `<impl>_mean_ms`,
`<ref>_median_ms` and `<ref>_over_<impl>` (VTL spells these `vtl_mean_ms` and `numpy_over_vtl`),
plus the untouched per-implementation records under `records`. `--merge vsl.json vtl.json
--json-out matrix.json` concatenates matrices from both repositories.

A ratio is `reference time / VSL time` for the same statistic on the same host. A value above 1
means the reference took longer **in that measurement**; it is not a ranking of the libraries.

### CUDA variants (#528)

`cuda_matrix_bench.v` runs `cublasDgemm` (f64, 256/512/1024) and the V-owned LayerNorm kernel
(f32 and f64, 4096x768 and 16384x1024) on pooled device buffers, and reports separately:

- `alloc_cold_ms` (`cudaMalloc` through the pool) and `alloc_pooled_ms` (reuse);
- `h2d_ms` and `d2h_ms` (pageable synchronous copies);
- `warmup_first_launch_ms` (first launch including lazy cuBLAS/PTX initialization; three warm-up
  launches are excluded from timing);
- the steady-state kernel time (`median_ms`, CUDA events on the device stream);
- `resident_total_ms` (H2D + kernel + D2H) and `end_to_end_ms` (the public pooled API call,
  including layout conversion; `end_to_end_min_ms` and `end_to_end_stddev_ms` show its spread);
- device name, CUDA runtime, driver-supported CUDA version, cuBLAS and cuDNN versions, precision,
  and the maximum error against the pure-V CPU result. LayerNorm reports `skipped` instead of
  timing the CPU fallback when the PTX kernel cannot load.

The VSL CPU backend (`vsl-cpu`: `blas.dgemm` and a scalar LayerNorm) and NumPy run the same
inputs. Ratios against the kernel-only time exclude transfers and must not be read as application
speed-ups; the matrix also reports ratios against `resident_total` and `end_to_end`. The suite is
gated on `nvidia-smi` and the CUDA headers, so it is `skipped` on runners without a GPU. Public
helpers added for this: `CudaDevice.runtime_info`, `cuda.StreamTimer` and
`compute.gemm_device_cuda`.

### scikit-learn, GSL and SciPy comparisons (#529)

Fixtures come from one splitmix64 stream (`Rng` in the V programs and `bench_records.Rng`) with
identical draw order and formulas, so both sides fit the same data. Every program verifies
convergence and agreement **before** timing; the aggregator then compares the declared
`check_*` outputs (coefficients, inertia, explained variance, sampled function values, final ODE
state) between implementations and withholds ratios on disagreement.

| Case | Fixture | VSL / reference | Agreement check |
| --- | --- | --- | --- |
| `linreg_fit_2000x16` | uniform X, linear y with bias | `LinReg.train` / `LinearRegression.fit` | coefficients, 1e-8 abs |
| `logreg_fit_2000x8` | uniform X, Bernoulli labels | `LogReg.train(use_newton)` / `LogisticRegression(C=inf, newton-cholesky)`, no penalty | gradient norm < 1e-8 and coefficients, 1e-6 abs |
| `kmeans_fit_5000x8_k5` | 5 well-separated blobs, k initial centroids taken from one blob | `Kmeans.train` / `KMeans(init=array, n_init=1, lloyd, tol=0)` | inertia, 1e-9 rel; both stop at a Lloyd fixed point |
| `pca_fit_2000x16_c3` | rank-3 signal plus noise | `PCA.fit` / `PCA(svd_solver=full)` | explained variance 1e-7 rel, absolute components 1e-6 |
| `special_*_100000` | 100k-point grids | `vsl.fun` / `scipy.special`, `gsl_sf_*` | 100 sampled values, per-function tolerance in `special_bench.v` |
| `ode_lotka_volterra_rk23` | non-stiff, rtol 1e-6, atol 1e-9 | `solve_rk23` / SciPy RK23, GSL `rk2` (embedded 2(3), not Bogacki-Shampine) | final state, 1e-3 abs |
| `ode_stiff_linear_implicit_euler` | `y' = -1000(y - cos t) - sin t` | `solve_implicit_euler` / SciPy BDF, GSL `rk1imp` | final state, 1e-3 abs |

Limitations to keep in mind when reading the numbers:

- Algorithms differ even when the task matches (normal equations vs SVD least squares, Jacobi
  eigensolver vs LAPACK SVD, different adaptive step controllers); counts such as `n_calls` are
  reported next to the times for that reason.
- scikit-learn and SciPy are measured per call through Python, including input validation; the
  special-function sweeps call SciPy once on a vector but VSL and GSL once per scalar.
- VSL estimators are single-threaded; references are pinned to one thread. Only pure-V results
  are reported unless the V build flag selects a C backend (`backend` is recorded).
- The logistic fixture is not separable; sizes are modest so that a full run takes about a minute.
- scikit-learn offline: unpack the wheels into an archive and add them to `PYTHONPATH`
  (`uv run --offline --with numpy --with scipy python ...`); without scikit-learn the `ml` cases are
  reported as `skipped`.

## Running Benchmarks

Run V commands from `~/.vmodules`, outside the VSL checkout. Every command uses
`VJOBS=2` and a memory-limited systemd scope; the cap depends on compilation or
runtime needs. Benchmarks are intentionally not part of the default test suite
because their timings depend on hardware and system load. Compile with
`-no-parallel -cc gcc -prod -cflags "-march=native"` on Linux, then execute the
binary in a separate scope so compiler time is excluded. `-prod` supplies the
production optimization flags (`-O3 -flto` for ordinary generated C units);
`-march=native` is only for local, same-machine measurements. Do not use global
fast-math or disable bounds checks for numerical comparisons. Compare VSL per task
with scientific libraries: BLAS/LAPACK/FFTW or GSL for numerical kernels, SciPy
for scientific operations, and scikit-learn for like-for-like estimator tasks.
NumPy can be an array-operation baseline, but does not represent VSL's full scope. Report the
active backend, compiler, thread count, and hardware for every result.

### Array-operation examples (NumPy baseline)

```sh
cd ~/.vmodules
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -prod -o /tmp/vsl-matmul ./vsl/benchmarks/vs_numpy/matmul_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-matmul
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -prod -o /tmp/vsl-gemv ./vsl/benchmarks/vs_numpy/gemv_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-gemv
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -prod -o /tmp/vsl-conv2d ./vsl/benchmarks/vs_numpy/conv2d_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-conv2d
```

See [vs_numpy/README.md](vs_numpy/README.md). Tracked in [#282](https://github.com/vlang-science/vsl/issues/282).

### FFT vs NumPy

The V and Python programs use the same real-valued f64 input, lengths,
warm-ups, and iteration counts. V reuses its PocketFFT plan and times only the
forward transform; input copying and plan creation are outside the timed region.
Install NumPy in the Python environment before running the baseline.

```sh
cd ~/.vmodules
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -prod -o /tmp/vsl-fft ./vsl/benchmarks/fft_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-fft
systemd-run --user --scope --quiet --property=MemoryMax=768M --property=MemorySwapMax=0 \
	-- env VJOBS=2 python3 ./vsl/benchmarks/fft_numpy_baseline.py
```

The two CSV tables report mean microseconds per call. Compare them on the same
machine; the implementations have different output layouts, so these numbers
compare execution time, not storage behavior.

### LAPACK vs SciPy

Use the matched [VSL vs SciPy LAPACK benchmark](./vs_scipy/README.md) for
linear solves, LU and Cholesky factorizations, and QR factorization. It compares
per-operation LAPACK backends rather than treating NumPy as a proxy for VSL's
broader scientific-library scope; the benchmark README records current LAPACK
correctness gaps that prevent wider comparisons.

For BLAS Level 1 AXPY, use the same [SciPy BLAS comparison](./vs_scipy/README.md)
and report the selected BLAS provider and thread count.

### Pure-V f32 Level 1 dot product

Compare the unit-stride f32 dot kernel with a scalar loop over the same fixed
input. The benchmark also reports each result's error against an f64
accumulation of the f32 inputs. Timings are hardware- and compiler-dependent.

```sh
cd ~/.vmodules
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -prod -o /tmp/vsl-f32-level1 ./vsl/benchmarks/float32_level1_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-f32-level1
```

The f64 unit-stride dot kernel has a matching benchmark:

```sh
cd ~/.vmodules
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -prod -o /tmp/vsl-f64-level1 ./vsl/benchmarks/float64_level1_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-f64-level1
```

The Level 1 BLAS dispatch benchmark compares the default pure-V SIMD kernels
with `sdot`, `ddot`, `daxpy`, and `dscal`, which can select portable AVX2 or
AVX2/FMA C kernels at runtime without `-march=native`. It checks results before
reporting times:

```sh
cd ~/.vmodules
systemd-run --user --scope -p MemoryMax=2G -p MemorySwapMax=0 -- env VJOBS=1 \
	v -no-parallel -cc gcc -prod -o /tmp/vsl-level1-dispatch \
	./vsl/benchmarks/level1_avx2_dispatch_bench.v
systemd-run --user --scope -p MemoryMax=2G -p MemorySwapMax=0 -- env VJOBS=1 \
	/tmp/vsl-level1-dispatch
```

The signed INT16 dot benchmark checks exact i64 checksums before timing the
scalar V reference and the runtime-dispatched BLAS implementation across small
quantized reductions and larger vectors:

```sh
cd ~/.vmodules
systemd-run --user --scope -p MemoryMax=2G -p MemorySwapMax=0 -p CPUQuota=200% -- env VJOBS=1 \
	v -no-parallel -cc gcc -prod -o /tmp/vsl-int16-dot \
	./vsl/benchmarks/int16_dot_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -p CPUQuota=200% -- env VJOBS=1 \
	/tmp/vsl-int16-dot
```

The GEMV benchmark similarly compares pure-V and dispatched row-major
`sgemv`/`dgemv` paths with padded leading dimensions in both transposed and
non-transposed layouts:

```sh
cd ~/.vmodules
systemd-run --user --scope -p MemoryMax=2G -p MemorySwapMax=0 -- env VJOBS=1 \
	v -no-parallel -cc gcc -prod -o /tmp/vsl-gemv-dispatch \
	./vsl/benchmarks/gemv_avx2_dispatch_bench.v
systemd-run --user --scope -p MemoryMax=2G -p MemorySwapMax=0 -- env VJOBS=1 \
	/tmp/vsl-gemv-dispatch
```

For a paired SciPy BLAS comparison and an f64 accuracy reference for the f32
dot kernel, see the [benchmark notes](./vs_numpy/README.md).

### Sparse CSR versus dense matrix-vector multiplication

`sparse_solvers_bench.v` compares CSR matvec with VSL's dense matrix-vector
operation on the same tridiagonal 1D Laplacian and f64 input. It checks the
results before timing, warms both paths, and reports per-call time, checksums,
and estimated array-payload bytes averaged over five timed samples. Dense
comparisons stop at 2048×2048; larger sizes report CSR only. Payload estimates
exclude V array headers, allocator overhead, and temporary workspaces. Matrix
construction, dense conversion, and
correctness checks are outside the timed regions; output allocation is included.
The dense operation may select a BLAS backend from the build flags, so record
those flags when comparing results. Run the program from `~/.vmodules` using the
resource-limited build/run pattern above. This single banded workload does not
establish a general sparsity crossover or predict other matrix structures.

### Sparse solver and Jacobi-preconditioner comparison

`sparse_solver_preconditioner_bench.v` solves two known-answer, row-scaled
tridiagonal systems. The symmetric positive-definite system compares
CG/Jacobi-PCG, restarted GMRES/right-Jacobi GMRES, and BiCGSTAB/right-Jacobi
BiCGSTAB. A diagonally dominant nonsymmetric system compares the GMRES and
BiCGSTAB pairs. Every result must converge and match the constructed solution
before timing. The CSV reports iteration count, residual norm, median, minimum,
and maximum solve times over five samples, plus a solution checksum; two
warmups are excluded. Matrix construction and right-hand-side generation are
outside the timed region. These generated workloads do not establish general
performance claims for other matrix structures or preconditioners.

Build and run it from `~/.vmodules` with the resource-limited pattern above:

```sh
v -prod -no-parallel -cc gcc -cflags "-march=native" \
	-o /tmp/vsl-sparse-solver-bench ./vsl/benchmarks/sparse_solver_preconditioner_bench.v
/tmp/vsl-sparse-solver-bench
```

### Sparse LU factorization and reusable solve

`sparse_lu_bench.v` builds a fixed tridiagonal f64 CSR system, validates the
solution and true residual, then reports factorization and solve timings
separately. Factorization samples include creation of a new factor each time;
solve samples reuse one factorization across repeated right-hand sides.
Matrix construction, right-hand-side creation, and correctness checks are
outside the timed regions. The generated system is a reproducible smoke
workload, not a general sparse-LU performance claim. Run from `~/.vmodules`
using the resource-limited benchmark pattern above:

```sh
v -prod -no-parallel -cc gcc -cflags "-march=native" \
	-o ./vsl-sparse-lu-bench ./vsl/benchmarks/sparse_lu_bench.v
./vsl-sparse-lu-bench
```

One sample run on an AMD Ryzen 9 5900X, Linux x86_64, V 0.5.2
(`4a23b18ca9`), with `VJOBS=1` and `v -prod run` using the default Pure V
backend produced the following results. Both systems have 128 rows and f64
values; the exact solution is `x[i] = (i % 13 - 6) / 7`, tolerance is `1e-8`,
the iteration cap is 512, GMRES restart is 20, and timings exclude two warmups
and report five samples. Times are microseconds; the checksum is the sum of the
solution's center value across timed runs.

| System | Solver | Iterations | Residual norm | Median µs | Min µs | Max µs | Checksum |
|--------|--------|-----------:|--------------:|----------:|-------:|-------:|---------:|
| SPD | CG | 86 | 2.798186e-06 | 270.261 | 196.000 | 312.670 | 4.28571416 |
| SPD | Jacobi-PCG | 12 | 1.812080e-06 | 41.048 | 35.567 | 53.100 | 4.28571428 |
| SPD | GMRES | 115 | 3.502907e-06 | 1587.857 | 1459.104 | 1676.244 | 4.28571419 |
| SPD | Right-Jacobi GMRES | 12 | 1.738593e-06 | 142.278 | 117.030 | 211.449 | 4.28571429 |
| SPD | BiCGSTAB | 65 | 3.385005e-06 | 486.177 | 440.000 | 494.563 | 4.28571429 |
| SPD | Right-Jacobi BiCGSTAB | 7 | 2.605855e-06 | 54.523 | 52.810 | 108.955 | 4.28571429 |
| Nonsymmetric | GMRES | 126 | 3.639929e-06 | 1487.468 | 1440.349 | 1539.085 | 4.28571438 |
| Nonsymmetric | Right-Jacobi GMRES | 14 | 1.589543e-06 | 132.009 | 129.965 | 138.582 | 4.28571429 |
| Nonsymmetric | BiCGSTAB | 59 | 2.984785e-06 | 389.325 | 346.133 | 397.631 | 4.28571424 |
| Nonsymmetric | Right-Jacobi BiCGSTAB | 7 | 2.834329e-06 | 47.470 | 46.347 | 55.224 | 4.28571425 |

These are single-run results from generated tridiagonal systems, not a general
solver or preconditioner performance claim.

The f32 L2 norm benchmark compares the SIMD fast path with its previous
scaled scalar algorithm on the same large vector and reports error against an
f64 accumulation:

```sh
cd ~/.vmodules
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -prod -o /tmp/vsl-f32-l2norm ./vsl/benchmarks/float32_l2norm_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-f32-l2norm
```

### MPI communication latency

The MPI benchmark measures two-rank send/receive round trips, broadcasts, and
root reductions for one and 1024 i64 values. Build once and launch two ranks:

```sh
cd ~/.vmodules
systemd-run --user --scope --quiet --property=MemoryMax=768M --property=MemorySwapMax=0 \
	-- env VJOBS=2 v -d vsl_mpi -cc gcc -o /tmp/vsl-mpi-bench \
	./vsl/benchmarks/mpi_bench.v
systemd-run --user --scope --quiet --property=MemoryMax=768M --property=MemorySwapMax=0 \
	-- mpirun --oversubscribe -n 2 /tmp/vsl-mpi-bench
```

### GPU smoke benchmarks

CUDA and Vulkan benchmark coverage is evolving. For release evidence, prefer
small scoped GPU smokes before running any heavy benchmark:

```sh
cd ~/.vmodules
systemd-run --user --scope --quiet --property=MemoryMax=768M --property=MemorySwapMax=0 \
	-- env VJOBS=2 VSL_TEST_VULKAN=1 v -prod -d vulkan test \
	./vsl/vulkan/compute/adam_step_vulkan_test.v
systemd-run --user --scope --quiet --property=MemoryMax=768M --property=MemorySwapMax=0 \
	-- env VJOBS=2 v -d cuda test ./vsl/cuda/examples/cuda_ops_test.v
```

If you run from `~/.vmodules`, prefix benchmark paths with `vsl/`.

The resident-buffer Vulkan GEMM benchmark compares kernel execution with
buffers allocated once and reused; it excludes host-to-device input transfer
and device-to-host output transfer. Run it from `~/.vmodules`:

```sh
cd ~/.vmodules
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -prod -d vulkan -o /tmp/vsl-vulkan-gemm ./vsl/benchmarks/vulkan_gemm_f32_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-vulkan-gemm
```

It reports the active K tile (16 or 32) and output tile (32 or 64) per size.
The 64×64 output tile reduces workgroups for larger matrices. These kernel-only
timings must not be presented as end-to-end GPU performance or compared
directly with CPU timings that include allocation or different thread counts.

### CUDA Buffer Pool and Zero-Copy Storage

`cuda_pool_bench.v` compares pooled vs unpooled repeated `gemm_cuda` and
`conv2d_cuda` execution, pageable `cudaMemcpy` vs pinned `cudaMallocHost` +
`cudaMemcpyAsync` transfer bandwidth, `ResidencyBuffer` zero-redundant-copy
telemetry, peak active/total pool bytes, `cudaMemGetInfo` VRAM delta, and host
RSS. Compile and run from `~/.vmodules`:

```sh
cd ~/.vmodules
systemd-run --user --scope --quiet -p MemoryMax=2G -p MemorySwapMax=0 \
	-p CPUQuota=150% -- /usr/bin/env VJOBS=1 \
	v -no-parallel -cc gcc -prod -cflags "-fno-lto" -d cuda \
	-o ./cuda_pool_bench.bin ./vsl/benchmarks/cuda_pool_bench.v
systemd-run --user --scope --quiet -p MemoryMax=2G -p MemorySwapMax=0 \
	-p CPUQuota=150% -- /usr/bin/env VJOBS=1 ./cuda_pool_bench.bin
rm -f ./cuda_pool_bench.bin
```

Recorded `-prod -d cuda` baseline on NVIDIA GeForce RTX 3060 (11928 MiB VRAM,
CUDA 13.5, GCC, `VJOBS=1`):

- **GEMM (`gemm_cuda`, 50 iters)**: `256×256` `8.349 ms` unpooled vs
  `5.078 ms` pooled (`1.64x`, `cache_misses=3`, `reuse_hits=162`,
  `peak_total_kib=1536`); `512×512` `15.366 ms` unpooled vs `10.009 ms`–`11.155 ms`
  pooled (`1.38x`, `cache_misses=3`, `reuse_hits=162`, `peak_total_kib=6144`).
- **Conv2D (`conv2d_cuda`, `4×16×32×32 -> 16×3×3`, 50 iters)**: `0.557 ms`
  unpooled vs `0.525 ms` pooled (`1.06x`, `cache_misses=3`, `reuse_hits=162`,
  `peak_total_kib=1056`, `vram_delta_kib=0`).
- **H2D / D2H bandwidth (16 MiB, 20 iters)**: pageable `6.27 GB/s` H2D /
  `4.99 GB/s` D2H vs pinned async `12.59 GB/s` H2D (`2.01x`) / `13.45 GB/s`
  D2H (`2.70x`), host RSS `762996 KiB`.
- **`ResidencyBuffer` (10 `to_device` + 10 `to_host` after stage)**:
  `to_device_calls=1`, `to_host_calls=0`, `skipped_transfers=19`.

### Run All Benchmarks

```sh
cd ~/.vmodules
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -prod -o /tmp/vsl-blas-bench ./vsl/benchmarks/blas_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-blas-bench
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -prod -o /tmp/vsl-lapack-bench ./vsl/benchmarks/lapack_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-lapack-bench
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -prod -o /tmp/vsl-backend-bench ./vsl/benchmarks/compare_backends.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-backend-bench
```

`compare_backends.v` measures the dgemm implementation selected at compile
time. Build and run it once without a backend define and once with
`-d vsl_blas_cblas` to compare separate results on the same hardware and with
the same compiler and thread settings; it does not time both backends in one
process.

### Run a C backend benchmark

The BLAS and LAPACK benchmark sizes are configured in their source files.
Edit the benchmark's size list when you need a different set. To select a C
backend, pass its compile-time define:

```sh
cd ~/.vmodules
systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=0 -- env VJOBS=2 \
	v -d vsl_blas_cblas -prod -o /tmp/vsl-blas-cblas ./vsl/benchmarks/blas_bench.v
systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=0 -- env VJOBS=2 /tmp/vsl-blas-cblas
```

## Benchmark Structure

- **`blas_bench.v`**: Comprehensive BLAS Level 1, 2, and 3 benchmarks
- **`cuda_pool_bench.v`**: CUDA `GpuBufferPool`, `PinnedHostBuffer` async
  transfer bandwidth, and `ResidencyBuffer` zero-copy benchmark
- **`sgemm_f32_bench.v`**: Single-precision `512×512` SGEMM benchmark paired
  with `vs_numpy/numpy_sgemm_f32_baseline.py`
- **`sgemm_avx2_bench.v`**: Multi-size (`128`–`1024`) and multi-transpose
  (`NN`/`NT`/`TN`/`TT`) `f32` SGEMM benchmark
- **`lapack_bench.v`**: LAPACK operation benchmarks (linear systems, factorizations, etc.)
- **`sparse_solvers_bench.v`**: CSR versus dense f64 matvec runtime and payload sizes
- **`sparse_solver_preconditioner_bench.v`**: CSR CG, GMRES, and BiCGSTAB
  iteration and timing with Jacobi preconditioning
- **`sparse_lu_bench.v`**: sparse LU factorization versus repeated solve timing
- **`compare_backends.v`**: Selected-backend dgemm benchmark; build once per backend for comparison
- **`fft_bench.v` and `fft_numpy_baseline.py`**: Real f64 forward FFT timing for VSL and NumPy
- **`mpi_bench.v`**: Two-rank MPI send/receive, broadcast, and reduction latency
- **`benchmark_utils.v`**: Shared utilities for benchmark setup and reporting

## Understanding Results

Benchmark results show:
- **Operation**: The BLAS/LAPACK function being benchmarked
- **Size**: Problem size (vector length, matrix dimensions)
- **Time**: Average execution time over multiple runs
- **Throughput**: Operations per second (where applicable)
- **GFLOPS**: Floating-point operations per second (for compute-intensive operations)

Example report shape:

| Operation | Size | Backend | Time | GFLOPS / ratio |
|-----------|------|---------|------|----------------|
| GEMM | 512 | pure V / C BLAS / NumPy | ms | backend-specific |
| Conv2D | `1x1x32x32`, `3x3` | VSL / NumPy reference | ms | ratio |

Do not compare numbers across machines without recording CPU/GPU model,
compiler flags, and backend flags.

## Performance Notes

- Benchmarks are run multiple times and averaged for accuracy
- Warm-up runs are performed before timing to account for cache effects
- Results may vary based on hardware, compiler optimizations, and system load
- Pure V backend performance is competitive with C backends for most operations

## Contributing

When adding new benchmarks:

1. Follow the existing benchmark structure
2. Use the `benchmark` module from V's standard library
3. Include multiple problem sizes
4. Document any special considerations
5. Ensure benchmarks are reproducible
