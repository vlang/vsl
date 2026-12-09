# VSL Roadmap

> **How to contribute to this roadmap:** pick an open scoped issue below, or open a new one with the [feature request template](.github/ISSUE_TEMPLATE/feature-request.yml), and align on scope, API shape, and module placement with maintainers **before writing code or opening a PR**. Every PR must link an issue (`Closes #n` or `Refs #n`); Danger.js fails PRs that do not. Planning across `vlang-science/vsl` and `vlang-science/vtl` is tracked on **[GitHub Project #1 (Vlang ML Roadmap)](https://github.com/orgs/vlang-science/projects/1)**. See [`AGENTS.md`](AGENTS.md), [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md), and [`CONTRIBUTING.md`](CONTRIBUTING.md).

**Repository:** [vlang-science/vsl](https://github.com/vlang-science/vsl) (numerical foundation) · **Tensor and ML layer:** [vlang-science/vtl](https://github.com/vlang-science/vtl) · **ML status notes:** [`docs/ML_ROADMAP.md`](docs/ML_ROADMAP.md) · **Parity tracker:** [`docs/SCIPY_GSL_PARITY.md`](docs/SCIPY_GSL_PARITY.md)

VSL owns the numerical foundation: linear algebra, special functions, solvers, statistics,
classical ML, and compute backends. Tensors, autograd, and neural networks belong in VTL. Do not
introduce new top-level directories without explicit issue approval.

---

## Recently Shipped

- **Public documentation zero debt:** `python3 tools/audit_public_docs.py --summary` reports
  `missing_public_docs=0` and is enforced in `v-lint.yml`.
- **BLAS:** runtime-dispatched AVX2+FMA packed 6x16 `sgemm` kernel (#628).
- **Numerics:** adaptive implicit Euler for stiff ODEs (#695), elliptic integrals and Jacobi
  functions (#694), confidence intervals and inferential tests (#692).
- **Compute backends:** CUDA (cuBLAS/cuDNN), Vulkan (GEMM, Conv2D, elementwise, fused Adam), and
  OpenCL backends behind `compute.ComputeContext`; reusable CUDA memory pool, pinned host memory,
  and residency API (#526).
- **Benchmarks:** `benchmarks/vs_numpy/` and `benchmarks/vs_scipy/` with a PR comment workflow.
- **Governance:** `AGENTS.md`, `docs/ARCHITECTURE.md`, issue-first contribution policy, and
  fork-safe Danger.js PR checks.

---

## Open Scoped Issues by Domain

Each row names the canonical module that should receive the change (see the placement table in
[`AGENTS.md`](AGENTS.md)).

### Machine Learning (`ml/`, `preprocessing/`, `metrics/`, `model_selection/`)

| Issue | Scope | Canonical target |
|---|---|---|
| [#514](https://github.com/vlang-science/vsl/issues/514) | Preprocessing transformers and pipelines | `preprocessing/` |
| [#516](https://github.com/vlang-science/vsl/issues/516) | Probabilistic and ensemble estimators | `ml/` |
| [#517](https://github.com/vlang-science/vsl/issues/517) | Broader regression estimator coverage | `ml/` |
| [#518](https://github.com/vlang-science/vsl/issues/518) | Clustering and decomposition estimators | `ml/` |
| [#580](https://github.com/vlang-science/vsl/issues/580) | Model persistence and portable export (must follow the persistence safety bar) | `ml/` |
| [#588](https://github.com/vlang-science/vsl/issues/588) | Leakage-safe feature selection APIs | `preprocessing/`, `model_selection/` |
| [#589](https://github.com/vlang-science/vsl/issues/589) | Probability calibration and threshold tuning | `ml/`, `metrics/` |

### Numerical Methods (`roots/`, `integrate/`, `ode/`, `poly/`, `dist/`, `deriv/`)

| Issue | Scope | Canonical target |
|---|---|---|
| [#520](https://github.com/vlang-science/vsl/issues/520) | Robust root-finding and minimization | `roots/` |
| [#521](https://github.com/vlang-science/vsl/issues/521) | Quadrature and ODE solver families | `integrate/`, `ode/` |
| [#522](https://github.com/vlang-science/vsl/issues/522) | Interpolation and spline families | `poly/` |
| [#523](https://github.com/vlang-science/vsl/issues/523) | Probability distributions and independent RNG state | `dist/` |
| [#564](https://github.com/vlang-science/vsl/issues/564) | Expanded numerical differentiation | `deriv/` |

### Special Functions and Precision (`fun/`, `float/`)

| Issue | Scope | Canonical target |
|---|---|---|
| [#65](https://github.com/vlang-science/vsl/issues/65) | Correctly rounded elementary functions for `f32` and `f64` | `float/`, `fun/` |
| [#541](https://github.com/vlang-science/vsl/issues/541) | Fractional and spherical Bessel functions | `fun/` |
| [#558](https://github.com/vlang-science/vsl/issues/558) | Broader special-function families | `fun/` |
| [#605](https://github.com/vlang-science/vsl/issues/605) | Pluggable number representations (decimal floats) | design discussion first; likely `float/` |

### Linear Algebra and Sparse (`la/`, `blas/`, `lapack/`)

| Issue | Scope | Canonical target |
|---|---|---|
| [#524](https://github.com/vlang-science/vsl/issues/524) | Sparse formats and iterative linear solvers | `la/` |
| [#567](https://github.com/vlang-science/vsl/issues/567) | Sparse direct solvers and reusable factorizations | `la/` |

### Signal and Image Processing (`fft/`)

| Issue | Scope | Canonical target |
|---|---|---|
| [#560](https://github.com/vlang-science/vsl/issues/560) | Filtering and wavelet APIs | `fft/` (placement to be confirmed in the issue) |
| [#585](https://github.com/vlang-science/vsl/issues/585) | Multidimensional image processing APIs | placement to be agreed in the issue; no new top-level module without approval |

### Compute Backends (`compute/`, `cuda/`, `vulkan/`, `vcl/`)

| Issue | Scope | Canonical target |
|---|---|---|
| [#525](https://github.com/vlang-science/vsl/issues/525) | `ComputeContext` device selection and workload dispatch | `compute/`, `cuda/` |
| [#550](https://github.com/vlang-science/vsl/issues/550) | Complete the LayerNorm GPU path and capability reporting | `cuda/compute/` |
| [#527](https://github.com/vlang-science/vsl/issues/527) | Cross-backend numerical stress coverage | `compute/` tests |

### Benchmarks, CI, and Documentation

| Issue | Scope | Canonical target |
|---|---|---|
| [#528](https://github.com/vlang-science/vsl/issues/528) | Benchmark CUDA variants against NumPy and CPU backends in CI | `benchmarks/`, `.github/workflows/` |
| [#529](https://github.com/vlang-science/vsl/issues/529) | Matched comparisons with scikit-learn and GSL | `benchmarks/` |
| [#530](https://github.com/vlang-science/vsl/issues/530) | End-to-end scikit-learn and GSL migration guides | `docs/` |

---

## Project Board Synchronization

All roadmap items across `vlang-science/vsl` and `vlang-science/vtl` are tracked on **[GitHub Project #1](https://github.com/orgs/vlang-science/projects/1)**. Maintainers synchronize issue states with:

```bash
./.github/scripts/sync-ml-project-8.sh
```

The script needs `gh` authentication with the `read:project` and `project` scopes.

---

## Cross-Repository Dependencies (`vsl` and `vtl`)

| Capability | Provided by VSL | Consumed by VTL |
|---|---|---|
| Dense and sparse linear algebra | `la/`, `blas/`, `lapack/` | `vtl.la` wrappers, `matmul`, solvers |
| CUDA (cuBLAS/cuDNN) | `cuda/`, `cuda/compute/` | `autograd_cuda`, `nn` forward and backward |
| Vulkan compute | `vulkan/`, `vulkan/compute/` | `f32` Linear, Conv2D, activations, fused Adam |
| OpenCL | `vcl/`, `vcl/compute/` | tensor transport (dispatch tracked in VTL) |
| Paired release | `v.mod` version | VTL pins `vsl@v<version>` |

VTL roadmap: <https://github.com/vlang-science/vtl/blob/main/ROADMAP.md>.

---

## Benchmark Strategy

- Compile benchmarks separately with `-prod` and execute the binary on its own; never time `v run`.
- Compare against NumPy and SciPy baselines in [`benchmarks/vs_numpy/`](benchmarks/vs_numpy/) and
  [`benchmarks/vs_scipy/`](benchmarks/vs_scipy/) with identical inputs, dtypes, and thread limits
  (`OPENBLAS_NUM_THREADS`, `OMP_NUM_THREADS`, `VJOBS`).
- Report hardware, V version, flags, and before/after numbers in the PR. See
  [`benchmarks/README.md`](benchmarks/README.md) and Section 8 of [`AGENTS.md`](AGENTS.md).
