# VSL Architecture Guide

This document describes the module boundaries, layout contracts, conditional compilation rules,
persistence safety bar, and verification model of `vlang-science/vsl`. For operational rules and
commands, see [`../AGENTS.md`](../AGENTS.md).

---

## 1. System Overview and the VSL / VTL Boundary

```text
+-------------------------------------------------------------------+
|              vlang-science/vtl (Tensor & ML layer)                |
|  Tensor[T] | autograd | nn | amp | quantization | datasets | npy   |
+---------------------------------+---------------------------------+
                                  | v.mod lockstep: vsl@v<version>
                                  v
+-------------------------------------------------------------------+
|            vlang-science/vsl (numerical foundation)               |
|  ml/ preprocessing/ metrics/ model_selection/ stats/ dist/ fit/   |
|  la/ (dense + sparse)  fft/  fun/  ode/ integrate/ roots/ poly/   |
|  blas/ (pure V, CBLAS, AVX2)  |  lapack/ (pure V, LAPACKE)        |
|  compute/ (backend dispatch) -> cuda/ | vulkan/ | vcl/            |
+-------------------------------------------------------------------+
```

![VSL architecture](assets/vsl-architecture.png)

Source diagram: [`assets/vsl-architecture.svg`](assets/vsl-architecture.svg).

- `vsl` declares `dependencies: []` in [`../v.mod`](../v.mod). It is a standalone scientific
  library and never imports `vtl`.
- `vtl` pins `vsl@v<version>` and builds tensors, autograd, and neural networks on top of VSL
  linear algebra and compute backends.
- Both repositories release in lockstep (`v<version>` tags). Public VSL signatures consumed by VTL
  (`la`, `blas`, `compute`, `cuda`, `vulkan`) change only with a paired issue.
- API stability tiers for the ML beta are in [`ML_BETA_API_REVIEW.md`](ML_BETA_API_REVIEW.md); the
  long-form ML plan is in [`ML_ROADMAP.md`](ML_ROADMAP.md).

### Placement rule

New numerical functionality extends the canonical module (see the placement table in
[`../AGENTS.md`](../AGENTS.md)). Tensors, autograd, and neural-network layers belong in VTL. A new
top-level directory or `v.mod` requires an approved issue and an update to `knownTopLevelDirs` in
[`../.github/danger/danger-core.mjs`](../.github/danger/danger-core.mjs).

---

## 2. Numerical Core

| Area | Modules | Notes |
|---|---|---|
| Dense and sparse linear algebra | `la/`, `blas/`, `lapack/` | `la.Matrix[T]` is row-major; sparse LU/triangular/BiCGSTAB live in `la/sparse_*.v` and `la/bicgstab.v` |
| Special functions and constants | `fun/`, `func/`, `consts/`, `float/`, `internal/prec/` | Precision helpers are internal |
| Calculus and ODEs | `deriv/`, `diff/`, `integrate/`, `ode/` | |
| Optimization and approximation | `roots/`, `poly/`, `fit/` | Interpolation and splines extend `poly/` |
| Statistics and probability | `stats/`, `dist/`, `noise/` | RNG and distributions extend `dist/` |
| Signal processing and FFT | `fft/`, `signal/` | PocketFFT C sources under `fft/pocket-fft`; portable windows, convolution, filtering, and Haar wavelets in `signal/` |
| Multidimensional image processing | `ndimage/` | Portable N-dimensional arrays, boundary modes, filters, Sobel, morphology, and connected-component labeling |
| Classical ML | `ml/`, `ml/nlp/`, `preprocessing/`, `metrics/`, `model_selection/` | Estimators implement the `ml` observer/data interfaces |
| I/O and visualization | `inout/csv`, `inout/h5`, `plot/` | HDF5 needs system libraries |
| Distributed | `mpi/` | `-d vsl_mpi` |

### BLAS dispatch

`blas/` exposes a single public API with interchangeable backends selected at compile time: pure V
(`blas64`, default), CBLAS/OpenBLAS (`-d vsl_blas_cblas`, with `-d vsl_blas_generic_cblas` for
generic CBLAS installs), and runtime-dispatched AVX2+FMA kernels (`level1_avx2.c`, packed `sgemm`
micro-kernels) selected through CPU feature detection. `lapack/` follows the same pattern with `-d
vsl_lapack_lapacke`.

### Vectorized elementwise math

`float/float64` and `float/float32` expose `exp_unitary_to`, `expm1_unitary_to`, `log_unitary_to`,
`log1p_unitary_to`, `tanh_unitary_to` and `sigmoid_unitary_to` for contiguous slices. They use the
same pattern as the BLAS kernels: an AVX2+FMA C kernel (`vmath_avx2.c`, about 1-1.5 ulp measured)
selected at runtime through CPUID, and a pure-V loop over `math.*` on other targets (TCC, non-x86).
`vmath_vectorized()` reports which path is active.

---

## 3. Layout Model: Row-Major Public API, Column-Major Kernels

- `la.Matrix[T]` stores `data []T` in row-major order (`o.data[i * o.n + j]`).
- `blas` provides row-major wrappers and explicit column-major `cm_*` functions
  (`blas/colmajor.v`, `blas/blas64/colmajor.v`).
- `compute` and `cuda/compute` accept row-major inputs and convert at the backend boundary via
  `row_to_col_major` / `col_to_row_major` (`to_internal()` / `from_internal()`; see
  `compute/layout.v` and `cuda/layout.v`), because cuBLAS, Vulkan, and VCL kernels are
  column-major internally.
- Public functions that take flat slices document their layout and leading dimensions in their doc
  comment.

---

## 4. Compute Backends

```text
vsl.compute.ComputeContext (Backend: auto | vulkan | vcl | cuda | cpu)
        |
        +-- compute/backend_cpu.v        CPU reference implementations (always available)
        +-- cuda/compute/                CUDA, cuBLAS, cuDNN       (-d cuda)
        +-- vulkan/compute/              Vulkan compute shaders    (-d vulkan)
        +-- vcl/compute/                 OpenCL kernels            (-d vsl_vcl_dlopencl for dlopen mode)
```

- `compute/` owns the backend-agnostic API (`gemm`, `gemv`, elementwise activations, `softmax`,
  `layernorm`, `conv2d`) and the CPU fallback. Backends register capabilities; unsupported
  operations return errors instead of silently falling back.
- Device runtime bindings (`cuda/`, `vulkan/`, `vcl/`) are C-interop modules (`*.c.v`, `_cfun*`,
  `_ctypes*`, `_cflags*`). Shader blobs (`vulkan/spv*.v`) are generated and excluded from the doc
  audit.
- Architecture decisions:
  [`adr/ADR-001-multi-backend-gpu-compute-vsl.md`](adr/ADR-001-multi-backend-gpu-compute-vsl.md)
  and [`adr/ADR-002-cuda-backward-kernels.md`](adr/ADR-002-cuda-backward-kernels.md). Operational
  docs: [`../cuda/README.md`](../cuda/README.md), [`../vulkan/README.md`](../vulkan/README.md),
  [`../vcl/README.md`](../vcl/README.md), [`../compute/README.md`](../compute/README.md).
- Open work: multi-GPU selection (#525), GPU memory pools (#526), cross-backend stress tests
  (#527), CUDA benchmarks in CI (#528), LayerNorm completion (#550). See
  [`../ROADMAP.md`](../ROADMAP.md).

---

## 5. Conditional Compilation (`_d_*` / `_notd_*`)

| Flag | Conditional files | Purpose |
|---|---|---|
| `vsl_blas_cblas`, `vsl_blas_generic_cblas` | `blas/*_d_vsl_blas_cblas*.v`, `blas/cflags_d_*.v` | OpenBLAS / generic CBLAS backend |
| `vsl_lapack_lapacke` | `lapack/*_d_vsl_lapack_lapacke.v`, `lapack/*_notd_*` | LAPACKE backend and pure-V fallback |
| `vulkan` | `compute/context_d_vulkan.v`, `compute/elementwise_d_vulkan.v`, `la/vulkan_d_vulkan.v` | Vulkan dispatch |
| `cuda` | `cuda/compute/layernorm_impl_d_cuda.v` and `_notd_` | V-owned LayerNorm PTX kernel (`cuda/kernels/`, regenerate with `build_ptx.sh`); cuDNN 9 has no LayerNorm |
| `vsl_mpi` | `la/sparse_config_d_vsl_mpi.v`, `la/sparse_config_notd_vsl_mpi.v` | MPI-aware sparse configuration |
| `vsl_vcl_dlopencl`, `vsl_vulkan_dlopen` | `vcl/_cfun*`, `vulkan/_cfun*` | Load OpenCL / Vulkan libraries with `dlopen` |

Rule: every `_d_<flag>.v` file whose symbols are called from unconditional code needs a
`_notd_<flag>.v` counterpart with identical signatures so default CPU builds compile cleanly.

---

## 6. Persistence Safety Bar

Artifact loaders (reference: `ml/logreg_persistence.v`) must: accept only regular files; bound
read size; decode strict JSON with an exact schema version, field allowlist, and finite-number
validation; write via a private sibling temp file with read-back verification; replace atomically
(`os.rename_dir` on POSIX, `MoveFileExW` on Windows); and validate every dimension and byte count
before allocating.

---

## 7. Testing, Docs, and Benchmark Architecture

- **Test runner:** [`../bin/test`](../bin/test) discovers packages with `*_test.v`, compiles
  examples, and accepts backend flags (`--use-cblas`, `--use-lapacke`, `--use-opencl`,
  `--use-vulkan`, `--use-cuda`). [`../bin/test-windows`](../bin/test-windows) runs the
  Windows-portable subset; `--check` verifies that every test directory is classified.
- **Local caps:** run one V process at a time under `systemd-run` (2 GiB, no swap, `VJOBS=1`); see
  Section 9 of [`../AGENTS.md`](../AGENTS.md).
- **Public docs gate:** [`../tools/audit_public_docs.py`](../tools/audit_public_docs.py) must
  report `missing_public_docs=0`; it runs in `v-lint.yml`.
- **Test independence:** never chain several `or { return }` blocks in one `fn test_*`.
- **Benchmarks:** [`../benchmarks/`](../benchmarks/) contains Level 1/2/3 BLAS, LAPACK, FFT,
  sparse, and backend comparisons plus `vs_numpy/` and `vs_scipy/` Python baselines. Compile with
  `-prod`, execute separately, pin thread counts, and report hardware and flags.
  `benchmark-pr-comment.yml` posts NumPy comparisons for qualifying PRs.
- **PR policy:** [`../dangerfile.js`](../dangerfile.js) delegates to
  [`../.github/danger/danger-core.mjs`](../.github/danger/danger-core.mjs); rules are unit-tested
  with `node --test .github/danger/dangerfile.test.mjs`. The workflow uses `pull_request_target`
  but checks out only the trusted base branch and never executes PR code.
