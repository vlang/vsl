# SciPy and GSL capability tracker

This page compares relevant scientific-computing capabilities in VSL with the
public APIs documented by SciPy and the GNU Scientific Library (GSL). It is a
scope and coverage map, not a claim of API, numerical, or performance parity.

## Reference versions and scope

- **SciPy 1.18.0**: [reference manual](https://docs.scipy.org/doc/scipy-1.18.0/reference/)
  and [release notes](https://docs.scipy.org/doc/scipy/release/1.18.0-notes.html).
- **GSL 2.8**: [reference manual](https://www.gnu.org/software/gsl/doc/html/).

The status describes the breadth of each domain relative to these libraries:

- **Implemented** means the named core capability is present in VSL; it does
  not imply complete API or edge-case parity.
- **Partial** means VSL has useful APIs in the domain but has material gaps in
  algorithm families, data types, semantics, or backend coverage.
- **Missing** means no comparable public VSL API was found in the source tree.

SciPy and GSL are broad libraries with different language and API designs. The
links below are domain references, not a promise that VSL will reproduce every
API. Recheck upstream documentation when updating this tracker.

## Capability matrix

| Domain | Status | VSL modules | Follow-up |
| --- | --- | --- | --- |
| Dense linear algebra and BLAS/LAPACK | Partial | [blas][vsl-blas], [la][vsl-la], [lapack][vsl-lapack] | #65, #529 |
| Sparse formats and solvers | Partial | [sparse APIs][vsl-sparse] | #524 more formats/preconditioners; #567 dtypes and backend coverage |
| Special functions | Partial | [fun][vsl-fun] | #540–#543, #556–#558 |
| Statistics and probability | Partial | [statistics][vsl-statistics], [dist][vsl-dist] | #523 broader distribution families, #559, #572 |
| Interpolation and splines | Partial | [fun][vsl-fun], [poly][vsl-poly] | #522 higher dimensions |
| Root finding and minimization | Partial | [roots][vsl-roots] | #520, #562 |
| Quadrature and ODE solvers | Partial | [integrate][vsl-integrate], [ode][vsl-ode] | #521 general dense output and broader ODE families |
| Fourier transforms | Partial | [fft][vsl-fft] | #527, #528 |
| Signal processing and wavelets | Partial | [fft][vsl-fft], [signal][vsl-signal] | #560 FIR/IIR design and further wavelets |
| Multidimensional image processing and morphology | Partial | [ndimage][vsl-ndimage] | #585 additional filters and connectivity options |
| ML | Partial | [ml][vsl-ml], [prep][vsl-preprocessing], [selection][vsl-model-selection], [metrics][vsl-metrics] | #514–#519, #529, #530 |
| Plotting and visualization | Partial | [plot][vsl-plot] | #545 |
| Device selection and accelerator backends | Partial | [compute][vsl-compute], [CUDA][vsl-cuda], [VCL][vsl-vcl], [Vulkan][vsl-vulkan] | #525–#528 |
| Numerical differentiation | Implemented, limited scope | [deriv][vsl-deriv] | #564 |

The rows are intentionally coarse. `vsl.fun` now has regularized incomplete
gamma and beta, plus the two real Lambert W branches
([#719](https://github.com/vlang-science/vsl/pull/719)); hypergeometric, zeta, and
orthogonal families remain open in
[#558](https://github.com/vlang-science/vsl/issues/558). In ML, `vsl.ml.PCA` now (fix(fun): overflow-safe Halley step in lambert_w0; correct lower-branch seed)
gamma and beta, plus real Legendre polynomials
([#720](https://github.com/vlang-science/vsl/pull/720)); hypergeometric, Lambert W,
zeta, associated Legendre, and other orthogonal families remain open in
[#558](https://github.com/vlang-science/vsl/issues/558). In ML, `vsl.ml.PCA` now (fix(fun): avoid intermediate overflow in legendre recurrence)
gamma and beta and the associated Legendre subfamily; hypergeometric, Lambert
W, zeta, Hermite and Laguerre families remain open in
[#558](https://github.com/vlang-science/vsl/issues/558). In ML, `vsl.ml.PCA` now (fix(fun): scale associated Legendre diagonal factors before multiplication)
provides a portable fit/transform/inverse-transform implementation using the
symmetric Jacobi eigensolver; DBSCAN, agglomerative clustering, and Gaussian
mixtures remain open in [#518](https://github.com/vlang-science/vsl/issues/518). In
`vsl.metrics`, sigmoid and isotonic calibration plus caller-partitioned
cross-fitted calibration are available; multiclass calibration remains open in
[#589](https://github.com/vlang-science/vsl/issues/589). `vsl.preprocessing` offers
variance, univariate, sequential-forward, and recursive feature-elimination
selectors; caller-supplied subset scoring keeps cross-validation inside the
scorer for leakage-safe use. Versioned JSON artifacts are available for `LogReg`
and `LinReg`; other estimators, ONNX export, and cross-version compatibility
matrices remain open in [#580](https://github.com/vlang-science/vsl/issues/580).
`vsl.ml.DecisionTreeRegressor` adds a deterministic CART regression tree; SVR
and boosting regressors remain open in
[#517](https://github.com/vlang-science/vsl/issues/517). `vsl.ml.AdaBoostClassifier`
adds a deterministic discrete AdaBoost ensemble with weighted stumps,
`decision_function`, and `predict_proba`; gradient boosting, ExtraTrees, voting,
and stacking remain open in [#516](https://github.com/vlang-science/vsl/issues/516).
`vsl.roots.solve_multivariate_newton` adds a safeguarded finite-difference
Newton solver for square systems, with iteration/evaluation diagnostics.
`vsl.la` now has a reusable pure-V sparse Cholesky factorization for symmetric
positive-definite CSR matrices with multiple right-hand sides;
backend-dispatched sparse direct solvers remain in
[#567](https://github.com/vlang-science/vsl/issues/567). `vsl.fun.bessel_jv` and
`bessel_iv` add real-order J and I; fractional Y and K remain open in
[#541](https://github.com/vlang-science/vsl/issues/541). `vsl.la.CCMatrix` now supports
validated matvec and transpose matvec; broader sparse formats and solvers remain
in [#524](https://github.com/vlang-science/vsl/issues/524). `vsl.preprocessing` now has
versioned, validated scaler artifacts for train/inference parity; artifacts for
the remaining transformers stay in
[#514](https://github.com/vlang-science/vsl/issues/514). `vsl.compute` now has shared
deterministic stress fixtures with shape/seed/tolerance diagnostics for GEMM,
GEMV, elementwise, reductions, and convolution; hosted cross-backend coverage
remains in [#527](https://github.com/vlang-science/vsl/issues/527). A matched VSL/NumPy
linear-fit benchmark with identical seeded fixtures and pre-timing verification
is available; broader scikit-learn and GSL comparisons remain in
[#529](https://github.com/vlang-science/vsl/issues/529). `vsl.compute` now has an explicit device policy and deterministic
partitioning layer; real multi-device execution remains in
[#525](https://github.com/vlang-science/vsl/issues/525). `vsl.ndimage` now provides N-dimensional arrays with five boundary modes,
Gaussian and median filters, Sobel gradients, binary morphology, and
face-connected component labeling; additional filter families and connectivity
options remain in [#585](https://github.com/vlang-science/vsl/issues/585). Authoritative API
references for each domain follow:

### Dense and sparse linear algebra

VSL provides portable BLAS/LAPACK routines and optional C backends, but its
routine and dtype coverage is narrower. Sparse support includes COO/CSR/CSC
conversion, CSR matvec, CG with Jacobi-PCG, restarted GMRES with right Jacobi,
BiCGSTAB with optional right-Jacobi preconditioning, and a first pure-V
partial-pivoted LU factorization for square f64 CSR matrices with reusable
single-right-hand-side solves. This LU implementation retains sparse row
storage but may incur dense worst-case fill-in; CSC, other dtypes, ordering
heuristics, and backend dispatch are not included. Sparse arithmetic and
broader preconditioner coverage remain limited; current performance
comparisons use specific generated systems rather than representative
application matrices.
See SciPy [`linalg`][scipy-linalg] and [`sparse`][scipy-sparse], and GSL
[`BLAS`][gsl-blas], [`linear algebra`][gsl-linalg],
[`sparse matrices`][gsl-spmatrix], and [`sparse solvers`][gsl-splinalg].

### Special functions

VSL includes gamma/log-gamma, digamma, error functions, integer-order
cylindrical and spherical Bessel functions, and selected other functions.
Inverse error functions shipped in [#540](https://github.com/vlang-science/vsl/issues/540).
Airy functions Ai, Bi and their derivatives, with scaled forms, ship in
[#556](https://github.com/vlang-science/vsl/issues/556) (`fun/airy.v`, validated against high-precision
references and the Wronskian identity; see `examples/airy_turning_point`).
Complete and incomplete elliptic integrals and Jacobi `sn`/`cn`/`dn` ship in
[#557](https://github.com/vlang-science/vsl/issues/557) (`fun/elliptic.v`, using the
parameter convention `m = k^2`, validated against independent numerical
references and the Jacobi identities; see `examples/elliptic_pendulum`).
The two real Lambert W branches, `fun.lambert_w0` and `fun.lambert_wm1`, ship in
[#719](https://github.com/vlang/vsl/pull/719) as part of
[#558](https://github.com/vlang/vsl/issues/558), with reference-value,
round-trip, and domain tests, plus `examples/lambert_w`; complex arguments and
vectorized forms remain open in
Real Legendre polynomials `fun.legendre(n, x)` for non-negative integer orders
ship in [#720](https://github.com/vlang/vsl/pull/720) as part of
endpoint, large-input, and derivative-identity tests plus
`examples/legendre`; associated Legendre functions, Hermite, Laguerre, and
complex arguments remain open in
[#558](https://github.com/vlang/vsl/issues/558).
Only the exponential-integral subfamily (`ei`, `e1` in `fun/ei.v`) is marked
implemented here, as part of [#558](https://github.com/vlang/vsl/issues/558);
see `examples/exponential_integrals`. The hypergeometric, Lambert W, zeta and
orthogonal families in #558 are not started, and the general `En(x)` family is
out of scope for this subfamily.
Dawson's integral F(x) ships in `fun/dawson.v` as part of the exponential/Dawson
subfamily tracked in [#558](https://github.com/vlang/vsl/issues/558); see
`examples/dawson_integral`. Only that subfamily is implemented; the remaining
families in #558 are still open.
Exponentially scaled modified Bessel functions `bessel_i0e`, `bessel_i1e`,
`bessel_k0e` and `bessel_k1e` ship in
[PR #752](https://github.com/vlang/vsl/pull/752), tracked under the umbrella
[#558](https://github.com/vlang/vsl/issues/558). Reference values, large-x
asymptotes and the scaled Wronskian identity are tested; see
`examples/scaled_bessel`. This is only the scaled I/K order-zero/one subfamily:
fractional and spherical Bessel functions in [#541](https://github.com/vlang/vsl/issues/541),
error estimators in [#543](https://github.com/vlang/vsl/issues/543), and the
other #558 families remain unimplemented.
Associated Legendre functions `P_l^m(x)` ship in
[PR #753](https://github.com/vlang/vsl/pull/753), tracked under the umbrella
[#558](https://github.com/vlang/vsl/issues/558). Reference values, recurrence
and parity identities, and the large-order diagonal are tested; see
`examples/associated_legendre`. Hypergeometric, Lambert W, zeta, Hermite and
Laguerre families in #558 remain unimplemented.
Gegenbauer (ultraspherical) polynomials C_n^lambda ship in
[#558](https://github.com/vlang/vsl/issues/558) (`fun/gegenbauer.v`, non-negative
integer orders with finite lambda/x and f64 overflow; see
`examples/gegenbauer_polynomials`). Other listed special-function families
remain unimplemented there.
Fractional Bessel functions, error-estimating variants beyond `bessel_j0_e`
and `bessel_j1_e`, and other special functions remain tracked in
[#541](https://github.com/vlang-science/vsl/issues/541), [#543](https://github.com/vlang-science/vsl/issues/543),
and [#558](https://github.com/vlang-science/vsl/issues/558).
Compare SciPy [`special`][scipy-special] and GSL [`special functions`][gsl-special].

### Statistics and probability

VSL has covariance/correlation, histogram binning with NumPy-compatible edge
inclusion, density estimates for non-uniform widths, and automatic bin-edge
selection using NumPy's `auto`, `fd`, `doane`, `scott`, `stone`, `rice`,
`sturges`, and `sqrt` rules.
`vsl.stats.summarize`
now provides one-pass mean, variance, standard deviation, and extrema for
finite samples; `vsl.stats.quantile` and `percentile` implement linear Type 7
interpolation, and weighted quantiles use NumPy's inverted-CDF method.
`vsl.dist` also provides a seeded, global-state-free PCG32 generator with
`split`/`fork` streams, core samplers (uniform, normal, exponential, gamma,
beta, binomial, Poisson), and PDF/CDF helpers; supported parameter bounds are
documented in its README.
Weighted histogram summaries support non-uniform bin widths and normalize
against total observation weight, including observations outside the range.
See the runnable [descriptive statistics example](../examples/stats_descriptive/README.md).
Configurable non-finite policies now cover summaries, quantiles, weighted
quantiles, histogram counts, and automatic bin selection; histogram operations
reject propagation because their outputs cannot represent NaN. Inferential
tests, confidence intervals, and probability distributions remain incomplete.
See the
[statistics module](../stats/README.md) and SciPy
[`stats`][scipy-stats]
and GSL [`statistics`][gsl-statistics], [`random generation`][gsl-rng], and
[`distributions`][gsl-randist]. Follow-ups: [#523](https://github.com/vlang-science/vsl/issues/523)
and [#572](https://github.com/vlang-science/vsl/issues/572).

### Interpolation, roots, optimization, quadrature, and ODEs

VSL has selected interpolation helpers and B-spline curves in `vsl.poly`,
together with linear, natural/clamped/periodic cubic-spline, and
shape-preserving PCHIP interpolators (each with value, derivative, and exact
integral APIs), Newton, bisection, a
public Brent root solver with bounded convergence diagnostics, bounded
derivative-free Golden-section and Brent minimizers for unimodal scalar
objectives, derivative-free Nelder-Mead for local multivariate minimization,
and analytic-gradient BFGS with Armijo backtracking for unconstrained local
minimization. VSL also has adaptive finite-interval 7/15-point Gauss-Kronrod
quadrature with estimated errors and execution limits, plus an adaptive
Bogacki-Shampine RK23 method for non-stiff initial-value systems with a
terminal scalar event callback, plus an A-stable adaptive implicit-Euler method
with Newton iteration and step doubling for stiff systems. Event localization
currently detects initial and exact accepted-step boundary roots and
sign-changing roots; it does not detect tangential roots. Broader optimization
methods, including limited-memory, trust-region, and constrained algorithms,
and general dense output remain missing.
See SciPy
[`interpolate`][scipy-interpolate],
[`optimize`][scipy-optimize], and [`integrate`][scipy-integrate], plus GSL
[`interpolation`][gsl-interp], [`roots`][gsl-roots], [`minimization`][gsl-min],
[`integration`][gsl-integration], and [`ODE solvers`][gsl-ode]. Track these in
[#520](https://github.com/vlang-science/vsl/issues/520), [#521](https://github.com/vlang-science/vsl/issues/521),
[#522](https://github.com/vlang-science/vsl/issues/522), and [#562](https://github.com/vlang-science/vsl/issues/562).
The existing VSL integration guide is not evidence of an implementation.

### FFT and signal processing

VSL wraps PocketFFT for common real and complex f32/f64 transforms. The
`vsl.signal` module adds symmetric/periodic windows (Hann, Hamming, Blackman,
Bartlett, boxcar, Kaiser), direct convolution and correlation with
`full`/`same`/`valid` output conventions, transposed direct-form-II FIR/IIR
filtering with reusable streaming state, and one-level orthonormal Haar
forward/inverse transforms. FIR/IIR design routines, resampling, filter-design
fixtures beyond hand-checked coefficients, and wavelet families other than
Haar are intentionally omitted; see [#560](https://github.com/vlang-science/vsl/issues/560).
See SciPy [`fft`][scipy-fft] and [`signal`][scipy-signal], and GSL [`FFT`][gsl-fft]
and [`wavelets`][gsl-wavelet]. Follow-ups: [#527](https://github.com/vlang-science/vsl/issues/527)
and [#528](https://github.com/vlang-science/vsl/issues/528).

### Multidimensional image processing

No comparable public API for neighborhood filters, image gradients, connected
components, or binary morphology was found. These N-dimensional operations are
distinct from the time-series filters, windows, convolution, and wavelets in
the signal-processing scope. SciPy's [`ndimage`][scipy-ndimage] is the
reference; VSL tracks the portable API and differential coverage in
[#585](https://github.com/vlang-science/vsl/issues/585).

### Machine learning, plotting, and backends

VSL has selected ML estimators and workflows; its coverage is much smaller than
scikit-learn. SciPy and GSL are not direct plotting-framework comparators;
VSL's model plotting adapters are tracked in [#545](https://github.com/vlang-science/vsl/issues/545).
VSL's optional CUDA, VCL/OpenCL, and Vulkan paths add backend capabilities, but
their supported operations depend on build flags, libraries, and hardware.
See the [scikit-learn API](https://scikit-learn.org/stable/api/index.html) and
follow-ups [#514](https://github.com/vlang-science/vsl/issues/514)–[#519](https://github.com/vlang-science/vsl/issues/519),
[#525](https://github.com/vlang-science/vsl/issues/525), [#526](https://github.com/vlang-science/vsl/issues/526),
[#529](https://github.com/vlang-science/vsl/issues/529), and [#530](https://github.com/vlang-science/vsl/issues/530).

### Numerical differentiation

VSL provides numerical differentiation; this status does not claim parity for
all methods, error estimates, or edge cases. Compare SciPy [`differentiate`][scipy-differentiate]
and GSL [`numerical differentiation`][gsl-diff]. VSL exposes multivariable
Jacobian estimates and symmetric Hessian estimates, both with per-entry error
estimates; continued coverage, including boundary-aware methods, is tracked in
[#564](https://github.com/vlang-science/vsl/issues/564).

[scipy-linalg]: https://docs.scipy.org/doc/scipy-1.18.0/reference/linalg.html
[scipy-sparse]: https://docs.scipy.org/doc/scipy-1.18.0/reference/sparse.html
[scipy-special]: https://docs.scipy.org/doc/scipy-1.18.0/reference/special.html
[scipy-stats]: https://docs.scipy.org/doc/scipy-1.18.0/reference/stats.html
[scipy-interpolate]: https://docs.scipy.org/doc/scipy-1.18.0/reference/interpolate.html
[scipy-optimize]: https://docs.scipy.org/doc/scipy-1.18.0/reference/optimize.html
[scipy-integrate]: https://docs.scipy.org/doc/scipy-1.18.0/reference/integrate.html
[scipy-fft]: https://docs.scipy.org/doc/scipy-1.18.0/reference/fft.html
[scipy-signal]: https://docs.scipy.org/doc/scipy-1.18.0/reference/signal.html
[scipy-ndimage]: https://docs.scipy.org/doc/scipy-1.18.0/reference/ndimage.html
[scipy-differentiate]: https://docs.scipy.org/doc/scipy-1.18.0/reference/differentiate.html
[gsl-blas]: https://www.gnu.org/software/gsl/doc/html/blas.html
[gsl-linalg]: https://www.gnu.org/software/gsl/doc/html/linalg.html
[gsl-spmatrix]: https://www.gnu.org/software/gsl/doc/html/spmatrix.html
[gsl-splinalg]: https://www.gnu.org/software/gsl/doc/html/splinalg.html
[gsl-special]: https://www.gnu.org/software/gsl/doc/html/specfunc.html
[gsl-statistics]: https://www.gnu.org/software/gsl/doc/html/statistics.html
[gsl-rng]: https://www.gnu.org/software/gsl/doc/html/rng.html
[gsl-randist]: https://www.gnu.org/software/gsl/doc/html/randist.html
[gsl-interp]: https://www.gnu.org/software/gsl/doc/html/interp.html
[gsl-roots]: https://www.gnu.org/software/gsl/doc/html/roots.html
[gsl-min]: https://www.gnu.org/software/gsl/doc/html/min.html
[gsl-integration]: https://www.gnu.org/software/gsl/doc/html/integration.html
[gsl-ode]: https://www.gnu.org/software/gsl/doc/html/ode-initval.html
[gsl-fft]: https://www.gnu.org/software/gsl/doc/html/fft.html
[gsl-wavelet]: https://www.gnu.org/software/gsl/doc/html/dwt.html
[gsl-diff]: https://www.gnu.org/software/gsl/doc/html/diff.html
[vsl-blas]: ../blas/README.md
[vsl-la]: ../la/README.md
[vsl-lapack]: ../lapack/README.md
[vsl-sparse]: ../la/sparse_matrix.v
[vsl-fun]: ../fun/README.md
[vsl-statistics]: ../la/statistics.v
[vsl-dist]: ../dist/README.md
[vsl-poly]: ../poly/README.md
[vsl-ndimage]: ../ndimage/README.md
[vsl-roots]: ../roots/README.md
[vsl-ode]: ../ode/README.md
[vsl-integrate]: ../integrate/README.md
[vsl-fft]: ../fft/README.md
[vsl-signal]: ../signal/README.md
[vsl-ml]: ../ml/README.md
[vsl-preprocessing]: ../preprocessing/README.md
[vsl-model-selection]: ../model_selection/README.md
[vsl-metrics]: ../metrics/README.md
[vsl-plot]: ../plot/README.md
[vsl-compute]: ../compute/README.md
[vsl-cuda]: ../cuda/README.md
[vsl-vcl]: ../vcl/README.md
[vsl-vulkan]: ../vulkan/README.md
[vsl-deriv]: ../deriv/README.md

## Benchmark evidence

Feature coverage and speed are separate questions. The [benchmark index](../benchmarks/README.md)
contains workload-specific comparisons; those measurements do not establish
overall superiority over SciPy, GSL, or scikit-learn. Compare equivalent
algorithms, inputs, precision, threading, and backend configuration, and keep
the environment and raw measurements with each result. VSL tracks matched ML
comparisons in [#529](https://github.com/vlang-science/vsl/issues/529) and accelerator
comparisons in [#528](https://github.com/vlang-science/vsl/issues/528).

## Updating this tracker

When adding or changing a row, verify the public VSL API in source and its
module documentation, then check the linked upstream reference. Keep status
claims bounded to what is implemented and tested. Split new gaps into focused
issues using the [feature request template](../.github/ISSUE_TEMPLATE/feature-request.yml)
and link them here.
