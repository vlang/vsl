# Changelog

All notable changes to `vlang-science/vsl` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Organization standards backfill: `MAINTAINERS.md`, `CHANGELOG.md`, `CITATION.cff`,
  `CODE_OF_CONDUCT.md`, consolidated `benchmarks/RESULTS.md`, and `Makefile`.
- Gradient boosting classifier/regressor (`ml`), STFT/ISTFT spectrogram (`signal`),
  unblocked LQ factorization (`lapack`), arbitrary-precision decimal (`float`), and CSR sparse
  arithmetic and multi-RHS sparse LU (`la`).

## [0.2.0-beta.6] - 2026-12-10

### Added
- Lockstep beta release paired with `vtl@v0.2.0-beta.6` and V `0.5.3` (`60dc762`).
- Runtime-dispatched AVX2+FMA BLAS/math kernels, `lapack64.dgesdd` divide-and-conquer SVD,
  sparse iterative/direct solvers, pooled CUDA residency/transfer telemetry, and unified
  benchmark matrix (`benchmarks/run_matrix.py`).

## [0.1.51] - 2025-11-12

### Added
- Foundation numerical modules (`blas`, `lapack`, `la`, `fft`, `fun`, `ode`, `integrate`,
  `roots`, `poly`, `dist`, `stats`, `ml`, `compute`, `cuda`, `vulkan`, `vcl`).
