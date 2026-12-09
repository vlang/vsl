# Matched linear-fit comparison

This pair compares one scientific kernel — fitting an ordinary least-squares
line through a deterministic synthetic fixture — between VSL and NumPy. It is a
first slice of [#529](https://github.com/vlang-science/vsl/issues/529), not a claim of
model-level parity with scikit-learn. See [README.md](README.md) for the broader
NumPy kernel benchmarks.

## Method

Both programs generate the **same** `512x8` samples with a splitmix64-style
stream seeded at `20261129`, and use the same coefficient rule
`beta[j] = (j % 5) - 2` with bias `1.25`. The NumPy baseline adds an explicit
ones column because VSL's `LinReg` fits its own intercept.

Both programs **verify before timing**: they refuse to report if the fitted
mean squared error exceeds `1e-18`. Fixture construction, `ml.Data` copying,
model creation, and the NumPy design matrix are built once **outside** the
timed region; their cost is reported separately as `setup_ms`. Both sides run
three warmup iterations and then time twenty repetitions of the solve only:
`LinReg.train()` on the V side and `np.linalg.lstsq` on the NumPy side.

The algorithms are not identical: `LinReg.train()` forms the covariance and
right-hand side and solves the normal equations with
`la.den_solve`, while `numpy.linalg.lstsq` uses the SVD driver `dgelsd`.
This compares these two public solve paths on the same data, not two
implementations of the same algorithm.

## Prerequisites and commands

Use a pinned, single-threaded NumPy build to match the pure-V side. Run from
the V modules directory (`~/.vmodules`), compile the V benchmark with `-prod`,
and execute the resulting binary separately so compiler time is excluded;
do not use `v run` for measurements.

```sh
python3 -m pip install numpy==2.5.4
cd ~/.vmodules
v -prod -cc gcc -o /tmp/vsl-linear-fit-bench ./vsl/benchmarks/vs_numpy/linear_fit_bench.v
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 /tmp/vsl-linear-fit-bench
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 \
	python3 ./vsl/benchmarks/vs_numpy/linear_fit_baseline.py
```

The V binary prints `backend` from the active build flags: `pure-v` for the
default build, `generic-cblas` for `-d vsl_blas_generic_cblas`, and
`openblas-cblas` for `-d vsl_blas_cblas`. Do not compare a C-backend build
against the pure-V numbers without recording the flag and backend. Add
`-cflags "-march=native"` only for local, CPU-specific results.

## Local sample result

Recorded on this development host (AMD Ryzen 7 5800HS with Radeon Graphics,
Windows, V 0.5.2 `9882064`, GCC 15.2.0, Python 3.13.12, NumPy 2.5.4,
`OPENBLAS_NUM_THREADS=1`, `OMP_NUM_THREADS=1`, 3 warmups and 20 repetitions).
The V binary was built with `-prod -cc gcc` and used the pure-V backend. These
are local numbers, not CI coverage.

```text
# VSL
implementation=vsl.ml.LinReg
backend=pure-v
fixture_seed=20261129
shape=512x8
warmups=3
repetitions=20
setup_ms=0.640000
verification_mse=2.862e-30
mean_fit_ms=0.066575

# NumPy
implementation=numpy.linalg.lstsq
numpy_version=2.5.4
python_version=3.13.12
backend=native-BLAS-via-numpy
fixture_seed=20261129
shape=512x8
warmups=3
repetitions=20
setup_ms=4.982000
verification_mse=4.804e-30
mean_fit_ms=0.072665
```

The fitted coefficients agree to round-off. On this host the VSL normal-equation
solve was slightly faster than NumPy's SVD solve for this single shape; that
does not generalize to other shapes, CPUs, thread counts, or backends. The
NumPy timing uses its wheel-provided native BLAS/LAPACK with one thread; the
V run has no BLAS threads.

## Limitations and missing comparisons

- scikit-learn and SciPy are not installed on the recording host; their
  comparisons are **skipped explicitly** rather than estimated.
- Only one estimator kernel and one shape are covered. Model-level workflows
  (preprocessing, cross-validation, metrics, serialization) are not timed
  here.
- The two solves use different algorithms (normal equations via `la.den_solve`
  versus SVD via `dgelsd`), so the timing is a matched-workload comparison,
  not a like-for-like algorithm comparison.
- CPU model, C compiler, build flags, backend label, and both thread counts
  are recorded above; reproduce them before publishing new numbers.
- GSL comparisons remain open under #529.
