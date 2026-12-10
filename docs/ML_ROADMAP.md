# VSL — ML Roadmap & Launch Tracking

Maintainer planning: **https://github.com/orgs/vlang-science/projects/1** (Vlang ML Roadmap — VSL + VTL; may require project access)

Repo roadmap: [ROADMAP.md](../ROADMAP.md) · CUDA: [cuda/README.md](../cuda/README.md)

## Done

| Issue | Topic |
|-------|--------|
| [#236](https://github.com/vlang-science/vsl/issues/236) | Multi-backend GPU architecture |
| [#237](https://github.com/vlang-science/vsl/issues/237)–[#239](https://github.com/vlang-science/vsl/issues/239) | Vulkan / CUDA / OpenCL foundations |
| [#280](https://github.com/vlang-science/vsl/issues/280) | Core CUDA kernels; LayerNorm follow-up: [#550](https://github.com/vlang-science/vsl/issues/550) |
| [#281](https://github.com/vlang-science/vsl/issues/281) | GPU numerical validation tests |
| [#282](https://github.com/vlang-science/vsl/issues/282) | vs NumPy benchmarks + PR comments |
| [#283](https://github.com/vlang-science/vsl/issues/283)–[#285](https://github.com/vlang-science/vsl/issues/285) | Vulkan gating, conv2d, `ComputeContext` tests |
| [#304](https://github.com/vlang-science/vsl/pull/304) | Vulkan Conv2D backward `d_weight` GEMM layout fix |
| [#305](https://github.com/vlang-science/vsl/pull/305) | Vulkan `vector_mul`, `vector_sqrt`, fused f32 `adam_step` shader |
| [#328](https://github.com/vlang-science/vsl/issues/328) | Expanded Windows test coverage and portable test-runner cleanup (#394) |
| [#534](https://github.com/vlang-science/vsl/issues/534) | Incremental and sample-weighted GaussianNB fitting (#536) |
| [#540](https://github.com/vlang-science/vsl/issues/540) | Inverse error functions with domain and tail coverage |
| [#547](https://github.com/vlang-science/vsl/issues/547) | Scaled complementary error function with positive-tail handling |
| [#546](https://github.com/vlang-science/vsl/issues/546)/[#561](https://github.com/vlang-science/vsl/pull/561) | SciPy/GSL capability parity tracker |
| [#562](https://github.com/vlang-science/vsl/issues/562)/[#563](https://github.com/vlang-science/vsl/pull/563) | Public Brent root solver with bounded diagnostics |
| [#559](https://github.com/vlang-science/vsl/issues/559)/[#582](https://github.com/vlang-science/vsl/pull/582) | Descriptive sample statistics and runnable example |
| [#807](https://github.com/vlang-science/vsl/pull/807) | Paired `v0.2.0-beta.4` release aligned with VTL `v0.2.0-beta.4` |
| [#808](https://github.com/vlang-science/vsl/pull/808)–[#811](https://github.com/vlang-science/vsl/pull/811) | 63 SciPy/GSL parity PRs across `dist/`, `stats/`, `integrate/`, `roots/`, and `fun/` |
| [#805](https://github.com/vlang-science/vsl/pull/805)/[#813](https://github.com/vlang-science/vsl/pull/813) | Unified portal (`vlang-science.github.io/vsl/`) & auto-close unlinked PR policy |

**VTL (downstream):** CUDA Phases 1–4, f32 autograd/training, Vulkan Linear,
Conv2D, ReLU/Sigmoid, and Adam are wired into the `nn_cifar10_vulkan` smoke.

## Beta gate (platform validation)

The OpenBLAS and macOS issues [#91](https://github.com/vlang-science/vsl/issues/91) and
[#330](https://github.com/vlang-science/vsl/issues/330) are closed after the build and
test-runner fixes landed. PR [#507](https://github.com/vlang-science/vsl/pull/507) was
merged on 2026-10-14. Its Windows job failed during **Setup V** before tests
ran; Linux and macOS jobs remained queued at the latest check. The merge does
not establish that exhaustive-test ranges pass on those platforms.

## Post-beta tracking

| Tracking item | Remaining work |
|---------------|----------------|
| [#160](https://github.com/vlang-science/vsl/issues/160) (closed) | Automatic GPU selection/partial offload; multi-GPU execution remains TODO. |
| Phase I | GPU memory pool / zero-copy |
| — | CUDA variants of `benchmarks/vs_numpy/` in CI |
| — | Extended Vulkan↔CUDA numerical cross-check |
| — | Vulkan persistent memory / reduced host sync for VTL training |

Issues #21 and #34 were closed on GitHub on 2026-10-13. Issue #21's
closure records the adoption of wide-vector/SIMD patterns across hot kernels;
it does not establish NumPy performance parity, so per-kernel comparisons
remain part of the benchmark suite. Issue #34's closure records operator
support for the arithmetic struct types present at that time.

**Current open issue inventory (checked 2026-12-09 — 23 open issues):**
The repository issue list and organization Projects (`#1`, `#2`) are the source of truth for
live status.

- [#65](https://github.com/vlang-science/vsl/issues/65) correctly rounded elementary functions for `f32` and `f64`
- [#514](https://github.com/vlang-science/vsl/issues/514) preprocessing transformers and pipelines
- [#516](https://github.com/vlang-science/vsl/issues/516) probabilistic and ensemble estimators
- [#517](https://github.com/vlang-science/vsl/issues/517) regression estimator coverage
- [#518](https://github.com/vlang-science/vsl/issues/518) clustering and decomposition
- [#522](https://github.com/vlang-science/vsl/issues/522) interpolation and splines
- [#524](https://github.com/vlang-science/vsl/issues/524) sparse formats and iterative solvers
- [#525](https://github.com/vlang-science/vsl/issues/525) `ComputeContext` device selection and multi-GPU dispatch
- [#527](https://github.com/vlang-science/vsl/issues/527) cross-backend numerical stress validation
- [#528](https://github.com/vlang-science/vsl/issues/528) CUDA benchmark variants
- [#529](https://github.com/vlang-science/vsl/issues/529) scikit-learn and GSL comparisons
- [#530](https://github.com/vlang-science/vsl/issues/530) migration guides
- [#541](https://github.com/vlang-science/vsl/issues/541) fractional-order and spherical Bessel families
- [#560](https://github.com/vlang-science/vsl/issues/560) signal processing and wavelet APIs
- [#564](https://github.com/vlang-science/vsl/issues/564) numerical differentiation coverage
- [#567](https://github.com/vlang-science/vsl/issues/567) sparse direct solvers and reusable factorizations
- [#580](https://github.com/vlang-science/vsl/issues/580) model persistence and portable export
- [#585](https://github.com/vlang-science/vsl/issues/585) multidimensional image filters and morphology (`vsl.ndimage`)
- [#588](https://github.com/vlang-science/vsl/issues/588) leakage-safe feature selection APIs
- [#589](https://github.com/vlang-science/vsl/issues/589) probability calibration and threshold tuning
- [#605](https://github.com/vlang-science/vsl/issues/605) pluggable number representations (decimal floats)
- [#718](https://github.com/vlang-science/vsl/issues/718) `lapack64` pure-V SVD/eigen performance follow-ups
- [#754](https://github.com/vlang-science/vsl/issues/754) explore PantheonSim for CPU-only functional testing of CUDA LayerNorm

Issue #559 closed through PR #582: descriptive summaries, quantiles, weighted
histograms, and a runnable example are now present. Issue #516 is partially
implemented: GaussianNB provides fitted class
statistics, configurable priors, variance smoothing, posterior probabilities,
and incremental/sample-weighted fitting (#534, completed by #536). Other Naive
Bayes variants and ensemble estimators remain open.
The ML beta uses VSL as a scientific and compute foundation. The stable beta
contract is the portable CPU/scientific surface plus `vsl.compute`; CUDA,
Vulkan, and VCL are opt-in experimental accelerators.

## Local development

```bash
v up
cd ~/.vmodules
v test ./vsl/blas ./vsl/la ./vsl/compute
# CUDA smoke
v -d cuda test ./vsl/cuda/examples/cuda_ops_test.v
# Vulkan (opt-in; avoid full `v test ./vsl/vulkan` on low-RAM hosts)
./vsl/bin/test --use-vulkan
VSL_TEST_VULKAN=1 VJOBS=1 v -prod -d vulkan test ./vsl/vulkan/compute/adam_step_vulkan_test.v
```

## Project boards

- **[Project #1 — Vlang ML Roadmap](https://github.com/orgs/vlang-science/projects/1)**
- **[Project #2 — VSL Scientific Computing & Numerics](https://github.com/orgs/vlang-science/projects/2)**
