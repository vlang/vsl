# AGENTS.md — Maintainer & AI Agent Guide for `vlang-science/vsl`

This file is the canonical operational contract for human maintainers and AI coding agents working
on `vlang-science/vsl`. Read it together with [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md),
[`ROADMAP.md`](ROADMAP.md), and [`CONTRIBUTING.md`](CONTRIBUTING.md) before modifying code.

---

## 1. Purpose and Ecosystem Boundary (VSL vs VTL)

`vsl` (`v.mod`: `name: 'vsl'`, `version: '0.2.0-beta.6'`, `dependencies: []`) is the **numerical foundation** of the V scientific stack. It has no dependency on [`vlang-science/vtl`](https://github.com/vlang-science/vtl); `vtl` depends on `vsl@v<version>`.

| Layer | Owns | Does NOT own |
|---|---|---|
| `vsl` (this repo) | BLAS/LAPACK, dense and sparse linear algebra, special functions, ODEs, quadrature, roots, polynomials/interpolation, FFT, statistics and distributions, classical ML estimators, plotting, MPI, multi-backend compute primitives (`compute/`, `cuda/`, `vulkan/`, `vcl/`) | N-dimensional tensors, broadcasting/ufuncs, autograd, neural-network layers/models/optimizers, mixed precision, quantization, dataset loaders |
| [`vtl`](https://github.com/vlang-science/vtl) | `Tensor[T]`, views/strides/broadcasting, `autograd/`, `nn/`, `amp/`, `quantization/`, tensor sparse formats, `datasets/`, `.npy`/`.npz` I/O | Reimplementing BLAS/LAPACK or GPU runtime bindings that already live in `vsl` |

Rule of thumb: if the feature needs a `Tensor[T]`, a gradient tape, or a neural-network layer, it
belongs in **VTL**. If it is a scalar/vector/matrix numerical algorithm or a hardware kernel
binding, it belongs in **VSL**. Both repositories publish lockstep `v<version>` tags; never change
a public VSL signature that VTL consumes without opening a paired issue in `vlang-science/vtl`.

---

## 2. Repository and Module Map

The map below reflects the real top-level tree of `main`.

| Path | Responsibility | Notes |
|---|---|---|
| `blas/`, `blas/blas64/` | BLAS Level 1/2/3 (pure V, optional CBLAS via `-d vsl_blas_cblas`, runtime-dispatched AVX2 kernels), column-major `cm_*` wrappers | Hot path; benchmark evidence required for changes |
| `lapack/`, `lapack/lapack64/` | LAPACK routines (pure V and optional LAPACKE via `-d vsl_lapack_lapacke`) | Paired `_d_`/`_notd_` files |
| `la/` | Dense `Matrix[T]` (row-major), sparse matrices, sparse LU/triangular and iterative (BiCGSTAB) solvers, accurate dot/sum helpers | Public linear-algebra entry point |
| `fft/` | FFT (PocketFFT bindings) | C code; Windows `ucrt_fma.def` |
| `signal/` | Portable signal processing (windows, convolution/correlation, FIR/IIR filtering, Haar wavelets) | Pure V; complements `fft/` |
| `ndimage/` | N-dimensional image processing (arrays, boundary modes, filters, Sobel, binary morphology, labeling) | Pure V |
| `fun/`, `func/`, `consts/`, `float/` | Special functions, function helpers, constants, float32/float64 helpers | `internal/prec/` holds precision helpers |
| `deriv/`, `diff/`, `integrate/`, `ode/`, `roots/`, `poly/` | Differentiation, integration, ODE solvers, root finding and minimization, polynomials and interpolation | Interpolation and splines go to `poly/` |
| `dist/`, `stats/`, `fit/`, `noise/`, `prime/`, `quaternion/`, `easings/` | Distributions and RNG, statistics, curve fitting, noise, number theory, quaternions, easing functions | RNG and distributions go to `dist/` |
| `ml/`, `ml/nlp/`, `preprocessing/`, `metrics/`, `model_selection/` | Classical machine learning, preprocessing, metrics, model selection | Persistence safety rules apply (Section 7) |
| `gm/`, `graph/`, `iter/`, `util/`, `errors/` | Geometry, graph algorithms, iterators, utilities, error helpers (`errors.error(reason, code)`) | |
| `inout/` (`csv/`, `h5/`) | CSV and HDF5 I/O | `inout/h5` requires system HDF5 |
| `plot/` | Plotting | |
| `mpi/` | MPI bindings (`-d vsl_mpi`) | |
| `compute/` | Backend-agnostic `ComputeContext` and `Backend` dispatch (`gemm`, `gemv`, elementwise, softmax, layernorm, conv2d), layout helpers | Public boundary is row-major |
| `cuda/` (`compute/`, `gpu/`, `examples/`) | CUDA, cuBLAS and cuDNN backend (`-d cuda`) | Internal storage is column-major |
| `vulkan/` (`compute/`, `internal/`, `shaders/`, `examples/`) | Vulkan compute backend (`-d vulkan`, optional `-d vsl_vulkan_dlopen`) | |
| `vcl/` (`compute/`, `internal/`) | OpenCL backend (`-d vsl_vcl_dlopencl` for dlopen mode) | |
| `benchmarks/` (`util/`, `vs_numpy/`, `vs_scipy/`) | Reproducible benchmark programs and Python baselines | Not release API |
| `examples/` | Runnable examples (one `main` per directory) | Compiled by `bin/test` unless `--skip-examples` |
| `bin/`, `tools/`, `.github/` | Test runners (`bin/test`, `bin/test-windows`), `tools/audit_public_docs.py`, CI and Danger.js | |
| `docs/`, `static/`, `docker/` | Guides, ADRs, assets, container images | `docs/adr/` records architecture decisions; public portal and API docs live in [`vlang-science.github.io`](https://vlang-science.github.io/vsl/) |

---

## 3. Strict Module Placement and Anti-Sprawl Policy

**Never create a new top-level directory or a new `v.mod` submodule** unless a GitHub issue
explicitly proposes and a maintainer approves it first. Danger.js warns on every PR that adds a
new top-level directory or `*/v.mod`. Repeated review feedback showed that standalone modules
fragment the API and duplicate existing code, so new functionality must extend the canonical
module.

| Functionality | Canonical location | Do NOT create |
|---|---|---|
| Random number generators, probability distributions | `dist/` | `random/`, `rng/` |
| Interpolation, splines, polynomial fitting | `poly/` (and `fit/` for regression fits) | `interpolate/`, `spline/` |
| Sparse formats and solvers | `la/` (`sparse_*.v`, `bicgstab.v`) | `sparse/` |
| Root finding, minimization | `roots/` | `optimize/` |
| Quadrature | `integrate/` | `quad/` |
| ODE and stiff solvers | `ode/` | `solvers/` |
| Special functions | `fun/` | `special/`, `gamma/` |
| FFT | `fft/` | `dft/` |
| Signal processing, filtering, windows, wavelets | `signal/` (FFT transforms remain in `fft/`) | `wavelets/`, `filters/` |
| Multidimensional image processing and morphology | `ndimage/` | `image/`, `morphology/` |
| Classical ML estimators, calibration, feature selection | `ml/`, `preprocessing/`, `metrics/`, `model_selection/` | `sklearn/`, `learn/` |
| New GPU kernels | the existing backend (`cuda/compute/`, `vulkan/compute/`, `vcl/compute/`) plus `compute/` dispatch | a fourth parallel backend tree |
| Tensors, autograd, neural networks | [`vlang-science/vtl`](https://github.com/vlang-science/vtl) | any of these in VSL |

> Sync note: when a PR legitimately adds a new top-level directory, update this table,
> `docs/ARCHITECTURE.md`, and `knownTopLevelDirs` in `.github/danger/danger-core.mjs` together.

---

## 4. Conditional Compilation (`_d_*` / `_notd_*`)

V selects files by suffix: `name_d_<flag>.v` compiles only with `-d <flag>`, `name_notd_<flag>.v`
only without it.

- Every `_d_<flag>.v` file that provides symbols used from unconditional code **must** have a
  paired `_notd_<flag>.v` stub with identical signatures, so default builds compile without `-d
  <flag>`. Examples: `compute/context_d_vulkan.v` and `compute/context_notd_vulkan.v`,
  `blas/oblas_d_vsl_blas_cblas.v` and `blas/oblas_notd_vsl_blas_cblas.v`,
  `lapack/lapack_d_vsl_lapack_lapacke.v` and `lapack/lapack_notd_vsl_lapack_lapacke.v`.
- Flags in use: `vsl_blas_cblas`, `vsl_blas_generic_cblas`, `vsl_lapack_lapacke`, `vsl_mpi`,
  `vsl_vcl_dlopencl`, `vsl_vulkan_dlopen`, `vulkan`, `cuda`, `cudnn_layernorm_cuda`.
- C bindings live in `*.c.v` files (`_cfun*`, `_ctypes*`, `_cflags*`); keep generated shader blobs
  (`spv*.v`) out of hand edits.
- Backend code at C boundaries should avoid instantiating generic types across module boundaries
  that V cannot specialize; prefer concrete `f32`/`f64` wrappers.

---

## 5. Layout Conventions (Row-Major vs Column-Major BLAS)

- `la.Matrix[T]` stores `data` in **row-major** order (`o.data[i * o.n + j]`). Row-major BLAS
  calls pass `lda = n`.
- `blas` exposes row-major wrappers and explicit column-major `cm_*` functions (`blas/colmajor.v`,
  `blas/blas64`). Reference BLAS and LAPACK are column-major internally; transposing by flipping
  the `trans` flag and swapping operand order is the standard way to use a column-major kernel on
  row-major data.
- `compute/` and `cuda/compute/` accept **row-major** inputs at the public boundary and convert at
  the backend boundary (`row_to_col_major`, `col_to_row_major`, `to_internal()`,
  `from_internal()`) because cuBLAS, Vulkan, and VCL kernels are column-major internally. Never
  leak column-major buffers through the public `compute` API.
- Always state the layout in the doc comment of any public function that takes a flat slice and
  leading dimensions.

---

## 6. Language, Error, Test and Doc Rules

- **Errors:** return `!` with `errors.error(reason, code)` (or `error(...)`) for invalid input
  rather than panicking, unless an established API documents a panic (for example, `dlange` with
  an invalid norm).
- **Public docs:** every `pub fn|struct|interface|enum|type|const` outside `examples/**`,
  `benchmarks/**`, `**/*_test.v`, `**/spv*.v`, `**/_cfun*.v`, `**/_ctypes*.v`, and `**/*.c.v` must
  have an immediate `//` doc comment (skipping `@[...]` attributes). Verify with `python3
  tools/audit_public_docs.py --summary` (must print `missing_public_docs=0`). CI runs this gate.
- **No dead assertions:** never chain several `or { return }` blocks in one `fn test_*`. The first
  early `return` skips every later assertion. Use one failure mode per test function or assert
  errors explicitly:

```v ignore
// BAD: the second call is unreachable if the first one errors
fn test_bad() {
	_ = op_one() or { return }
	_ = op_two() or { return }
}

// GOOD: one failure mode per test, explicit error assertion
fn test_op_one_rejects_empty() {
	if _ := op_one([]) {
		assert false, 'expected an error for empty input'
	}
}
```

- **Windows portability:** new test directories must be registered in `bin/test-windows`
  (`portable_packages` or `excluded_test_dirs`). `./bin/test-windows --check` validates that every
  directory with `*_test.v` is classified.
- **Tolerances:** use tolerance-based assertions for floating-point comparisons.

---

## 7. Persistence and Input Safety

Model and artifact loaders (for example `ml/logreg_persistence.v`) follow a strict security bar
that every new persistence API must match:

1. Accept only regular files (`os.stat` + `get_filetype() == .regular`); reject symlinks, devices,
   and directories.
2. Bound reads with a documented maximum artifact size and read in a bounded stream.
3. Decode with strict JSON (`json2.decode[...](..., strict: true)`), an exact schema version, an
   exact field allowlist, and finite `f64` checks.
4. Write through a private sibling temporary file, read it back to verify, then replace atomically
   (`os.rename_dir` on POSIX, `MoveFileExW` on Windows via `*_windows.c.v`).
5. Validate dimensions and `i64` byte counts before allocating; never trust lengths from a file.

---

## 8. Benchmark Evidence Rules

- Performance claims need reproducible evidence in the PR: command, hardware, V version and
  commit, flags, thread settings, and before/after numbers.
- Never time `v run`. Compile the benchmark separately with `-prod` (on Linux CI: `-prod
  -no-prod-options -cflags -O3 -cflags -fno-lto`) and execute the binary on its own.
- Pin `OPENBLAS_NUM_THREADS`, `OMP_NUM_THREADS`, and `VJOBS`; warm up outside the timed loop;
  compare against NumPy/SciPy baselines in `benchmarks/vs_numpy/` and `benchmarks/vs_scipy/` using
  identical inputs and dtypes.
- Changes to `blas/**`, `lapack/**`, `fft/**`, `la/**`, `ml/**`, or `compute/**` should be
  accompanied by benchmark numbers or an explicit statement of why none apply.
  `.github/workflows/benchmark-pr-comment.yml` publishes NumPy comparisons for qualifying PRs.

---

## 9. Mandatory Local Verification and Resource Caps

V compiler runs can consume several GiB. Before any local `v` invocation, check `pgrep -a -x v`,
run **one V process at a time**, and cap memory with `systemd-run` from the parent directory that
contains `vsl` (for example `~/.vmodules`):

```bash
# 0. Ensure no competing V compiler process is active
pgrep -a -x v || true

# 1. Targeted module test (2 GiB cap, no swap, VJOBS=1)
systemd-run --user --scope --quiet --working-directory="$HOME/.vmodules" \
  -p MemoryMax=2G -p MemorySwapMax=0 -p CPUQuota=150% /usr/bin/env VJOBS=1 \
  v -no-parallel -cc gcc test ./vsl/blas/

# 2. Formatting and Markdown checks for the files you changed
systemd-run --user --scope --quiet --working-directory="$HOME/.vmodules" \
  -p MemoryMax=2G -p MemorySwapMax=0 -p CPUQuota=150% /usr/bin/env VJOBS=1 \
  v -no-parallel -cc gcc fmt -verify ./vsl/la/blas.v
systemd-run --user --scope --quiet --working-directory="$HOME/.vmodules" \
  -p MemoryMax=2G -p MemorySwapMax=0 -p CPUQuota=150% /usr/bin/env VJOBS=1 \
  v -no-parallel -cc gcc check-md -hide-warnings ./vsl/AGENTS.md ./vsl/ROADMAP.md

# 3. Repository gates (no V compiler needed)
cd "$HOME/.vmodules/vsl"
python3 tools/audit_public_docs.py --summary   # MUST print missing_public_docs=0
./bin/test-windows --check
bash -n bin/test bin/test-windows
node --test .github/danger/dangerfile.test.mjs
```

Do not run the full suite or `--prod` suites locally; use targeted package tests and let CI run
the matrix. Never use `systemd-run` on GitHub-hosted runners.

---

## 10. Issue-First PR and Commit Hygiene

- Every PR **must** reference a discussed GitHub issue (`Closes #<n>`, `Fixes #<n>`, `Resolves #<n>`, `Refs #<n>`, or an issue URL) in its title or description. Danger.js fails PRs without a linked issue. Pick an issue from [`ROADMAP.md`](ROADMAP.md) or [GitHub Project #1](https://github.com/orgs/vlang-science/projects/1), or open one first and align on scope and module placement.
- Write commits, PRs, issues, and docs in English using Conventional Commits or area prefixes
  (`blas:`, `la:`, `ml:`, `compute:`, `cuda:`, `docs:`, `ci:`, `tests:`, `bench:`).
- Branch from an up-to-date `upstream/main`; follow [`CONTRIBUTING.md`](CONTRIBUTING.md) and
  [`.github/PULL_REQUEST_TEMPLATE.md`](.github/PULL_REQUEST_TEMPLATE.md). Never commit
  `node_modules/`, secrets, or build artifacts. Preserve contributor authorship when moving or
  rebasing work.

---

## 11. CI Enforcement Map

| Workflow | Trigger | What it enforces |
|---|---|---|
| `.github/workflows/ci.yml` | PR / `main` | Linux (pure-V, C backends), macOS, Windows smoke test matrix; examples |
| `.github/workflows/v-lint.yml` | PR / `main` (`**.md`, `**.v`) | `v check-md`, `v fmt -verify`, `audit_public_docs.py --summary` |
| `.github/workflows/danger.yml` | `pull_request_target` (fork-safe) | Linked issue (fail), new top-level dir, PR size, `.v` changes without tests, docs-audit reminder |
| `.github/workflows/benchmark-pr-comment.yml` | PR touching kernels or benchmarks | NumPy comparison comment |
| `.github/workflows/mega-linter.yml` | PR / `main` | Broad lint sweep |
