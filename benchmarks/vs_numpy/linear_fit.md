# Matched linear-fit comparison

This pair compares one scientific kernel — fitting an ordinary least-squares
line through a deterministic synthetic fixture — between VSL and NumPy. It is a
first slice of [#529](https://github.com/vlang/vsl/issues/529), not a claim of
model-level parity with scikit-learn. See [README.md](README.md) for the broader
NumPy kernel benchmarks.

## Method

Both programs generate the **same** `512x8` samples with a splitmix64-style
stream seeded at `20261129`, and use the same coefficient rule
`beta[j] = (j % 5) - 2` with bias `1.25`.

Both programs **verify before timing**: they refuse to report if the fitted
mean squared error exceeds `1e-18`. The timed region contains only repeated
fits (20 by default); fixture construction and verification are outside it.
The NumPy baseline adds an explicit ones column because VSL's `LinReg` fits its
own intercept.

Run from the V modules directory:

```sh
cd ~/.vmodules
v run ./vsl/benchmarks/vs_numpy/linear_fit_bench.v
python3 ./vsl/benchmarks/vs_numpy/linear_fit_baseline.py
```

## Local sample result

Recorded on the development host (Windows, Python 3.14.6, NumPy 2.5.4, V 0.5.2,
VSL built in debug mode with the default compiler). These are local numbers,
not CI coverage.

```text
# VSL
implementation=vsl.ml.LinReg
backend=pure-v
fixture_seed=20261129
shape=512x8
repetitions=20
verification_mse=3.088e-30
mean_fit_ms=1.330075

# NumPy
implementation=numpy.linalg.lstsq
numpy_version=2.5.4
python_version=3.14.6
backend=native-BLAS-via-numpy
fixture_seed=20261129
shape=512x8
repetitions=20
verification_mse=5.921e-30
mean_fit_ms=0.048690
```

The fitted coefficients agree to round-off. The VSL pure-V fit is roughly 27x
slower on this host and this workload; no conclusion about other shapes, thread
counts, or backends is implied.

## Limitations and missing comparisons

- scikit-learn and SciPy are not installed on the recording host; their
  comparisons are **skipped explicitly** rather than estimated.
- Only one estimator kernel and one shape are covered. Model-level workflows
  (preprocessing, cross-validation, metrics, serialization) are described in
  the [migration guide](../../docs/migrations/scikit-learn.md), but are not
  timed here.
- The NumPy timing includes the LAPACK call through NumPy's native library;
  hardware and BLAS implementation are not pinned by this script. Report them
  manually when publishing results.
- GSL comparisons remain open under #529.
