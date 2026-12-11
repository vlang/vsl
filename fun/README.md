# Special Functions (fun) Module

The `vsl.fun` module provides a comprehensive collection of special mathematical
functions commonly used in scientific computing, engineering, and mathematical
analysis.

## 🚀 Features

### Bessel Functions
- Cylindrical J, Y, I, and K functions support integer orders, including
  common order-zero and order-one variants.
- `bessel_jv(v, x)` and `bessel_iv(v, x)` support real non-negative orders and
  non-negative arguments for the J and I families. J uses the power series for
  `x < 15`, a downward recurrence for moderate arguments and larger orders, and
  Hankel's asymptotic expansion only when `x` exceeds both 25 and `v² + 10`; I
  uses the all-positive series.
- `bessel_yv(v, x)` and `bessel_kv(v, x)` support real non-negative orders that
  are at least 1e-4 away from an integer, and positive arguments, for the Y and
  K families. Y uses the reflection formula with Hankel's asymptotic expansion
  for large `x`; K uses the reflection formula for moderate `x` and its
  descending asymptotic series for large `x`. Orders near an integer are
  rejected because the reflection formulas cancel there; use `bessel_yn` or
  `bessel_kn` for integer orders.
- Spherical `j_n`, `y_n`, `i_n` and `k_n` functions support non-negative integer
  orders. `i_n` uses a series for small arguments and a normalized downward
  recurrence otherwise; `k_n` uses the stable upward recurrence with the
  exponential factor kept separate.
- `bessel_i0e`, `bessel_i1e`, `bessel_k0e` and `bessel_k1e` return exponentially
  scaled I/K forms for orders zero and one. I variants accept finite `x` (NaN
  and infinity yield NaN); K variants require `x > 0`. Large arguments reuse the
  asymptotic rational approximations without their exponential factor, so the
  scaled results stay finite where unscaled I/K overflow or underflow. Reference
  tests use ~1e-13 absolute tolerance near `x=1` and 2e-6 (I) / 1e-7 (K)
  absolute tolerance against the large-`x` asymptotes. Complex/vector variants
  and error estimates are intentionally omitted; see `examples/scaled_bessel`.

### Associated Legendre Functions
- `associated_legendre(l, m, x)` returns the degree-`l`, order-`m` associated
  Legendre function `P_l^m(x)` with the Condon-Shortley phase for integer
  `l >= m >= 0` and `|x| <= 1`; `m = 0` gives the ordinary Legendre polynomial.
  NaN is returned for negative/invalid parameters, `|x| > 1`, NaN and infinity.
- Each diagonal factor is combined with `sqrt(1-x*x)` before multiplication, so
  the double factorial cannot overflow before the small endpoint factor is
  applied; results whose true magnitude exceeds `f64` still overflow. Reference
  tests use ~1e-14 absolute tolerance for small orders, 1e-12 relative tolerance
  for `P_160^160(0.99)` and exact zero at `x = ±1`. Real/complex orders, error
  estimates and alternative normalizations are intentionally omitted; see
  `examples/associated_legendre`.

### Airy Functions
- `airy(x)` returns `AiryValues{ai, bi, aip, bip, err}`: Ai, Bi and their first
  derivatives, with `err` bounding the absolute error of the four values.
- `airy_scaled(x)` returns the SciPy `airye` forms: for x >= 0, Ai and Ai' times
  `exp(zeta)` and Bi and Bi' times `exp(-zeta)`, with `zeta = 2/3 x^(3/2)`. For x < 0
  nothing is scaled.
- Convenience functions `airy_ai`, `airy_bi`, `airy_aip` and `airy_bip` return single values.
- Method: double-double Maclaurin series on `|x| <= 8`; oscillatory asymptotic expansion
  for `x < -8` (relative error about 1e-14 at x = -8); decaying asymptotic expansion for
  `x > 8` (relative error about 1e-13 at x = 8). Measured against 140-digit references, the
  series region is held to 1e-13 relative error and the asymptotic regions to 1e-12.
- Special values: NaN propagates; `Ai(+inf) = Ai'(+inf) = 0`, `Bi(+inf) = Bi'(+inf) = +inf`;
  every value is NaN at `-inf`. Unscaled Bi and Bi' overflow to `+inf` beyond x of about 104.
- Accuracy for `x < -1e6` degrades roughly with `zeta * 2.2e-16`, because the phase of the
  oscillation is rounded in double precision; `err` includes this term.

### Gamma Functions
- **Gamma Function**: Γ(x) and related functions
- **Log Gamma**: Numerically stable logarithmic form
- **Complex Gamma**: Support for complex arguments
- **Digamma Function**: Ψ(x) - logarithmic derivative of gamma
- **Regularized Incomplete Gamma**: `gammainc(a, x)` = P(a, x) and
  `gammaincc(a, x)` = Q(a, x) for `a > 0`, `x >= 0`; series for `x < a+1`
  and a continued fraction beyond.
- **Regularized Incomplete Beta**: `betainc(a, b, x)` = I_x(a, b) for
  `a, b > 0`, `x` in `[0, 1]`; uses the symmetry
  I_x(a,b) = 1 - I_{1-x}(b,a) for convergence.

### Error Functions
- **Error Function**: erf(x) and complementary erfc(x)
- Inverse error functions `erf_inv(x)` and `erfc_inv(x)` handle finite domains,
  endpoints, and tails.
- The scaled complementary error function `erfcx(x)` uses a positive-tail
  expansion to avoid overflow and underflow. It returns zero at positive
  infinity and may overflow for sufficiently negative finite inputs.

### Exponential Integrals
- `ei(x)` returns Ei(x) for all finite real x; `ei(0) = -inf`, and NaN or
  infinite inputs return NaN. Negative arguments use the identity
  `Ei(-x) = -E1(x)`. `e1(x)` returns E1(x) for `x > 0`; zero, negative, NaN
  and infinite inputs return NaN.
- Ei on `0 < x <= 40` uses the all-positive Maclaurin series (about 1e-14
  relative); above 40 it uses an optimally truncated asymptotic expansion
  (about 1e-12 relative, approaching machine precision as x grows). Large
  arguments are evaluated in a scaled form so a representable result such as
  `Ei(710)` does not overflow, while a genuinely unrepresentable result is
  still +inf.
- E1 on `0 < x < 8` uses the convergent alternating series (absolute error
  about 5e-15 at x = 8), on `8 <= x < 40` a Lentz continued fraction, and on
  `x >= 40` an optimally truncated asymptotic expansion. Both non-series
  paths keep full double precision across their branch boundaries.
- Reference-value tests cover both sides of each switch, including x = 8 and
  negative Ei inputs, the `E1(x) = -Ei(-x)` identity and the derivative
  recurrence `Ei'(x) = exp(x)/x`. Complex arguments and the general `En(x)`
  family are intentionally omitted. See `examples/exponential_integrals`.

### Dawson Integral
- `dawson(x)` returns F(x) = exp(-x^2) * integral_0^x exp(t^2) dt for finite x.
  It is odd, and NaN or infinite inputs return NaN.
- For `|x| <= 5` the positive-term Maclaurin series of the integral is summed
  and scaled by `exp(-x^2)` once at the end, so there is no cancellation;
  absolute error is at the rounding level (below 1e-15).
- For `|x| > 5` the asymptotic expansion `F(x) ~ 1/(2x) * sum_k
  (2k-1)!!/(2x^2)^k` is summed through its smallest term. Relative error is
  below 1e-10 immediately above the boundary and approaches machine precision
  as `|x|` grows. Reference-value tests cover `|x|` in (5, 50], including the
  boundary, plus the odd-symmetry identity. See `examples/dawson_integral`.

### Interpolation
- **Cubic Interpolation**: Smooth curve fitting
- **Quadratic Interpolation**: Efficient polynomial fitting
- **Data Interpolation**: General-purpose data fitting

### Trigonometric and Sinusoid Functions
- Sine and cosine functions with error estimates.
- Parameterized sinusoid helpers for fitting and Fourier approximations.

## 📖 Usage Examples

### Bessel Function Example

```v
import vsl.fun

// Standard Bessel function of the first kind
x := 2.5
order := 1
result := fun.bessel_jn(order, x)
println('J_1(2.5) = ${result}')

// Modified Bessel function
result_i := fun.bessel_in(order, x)
println('I_1(2.5) = ${result_i}')

// Spherical Bessel functions use non-negative integer orders.
spherical_j := fun.spherical_bessel_jn(2, x)
spherical_y := fun.spherical_bessel_yn(2, x)
println('j_2(2.5) = ${spherical_j}; y_2(2.5) = ${spherical_y}')
```

### Gamma Function Example

```v
import vsl.fun

// Standard gamma function
x := 3.5
gamma_val := fun.gamma(x)
println('Γ(3.5) = ${gamma_val}')

// Log gamma for large arguments (numerically stable)
log_gamma_val := fun.log_gamma(x)
println('ln(Γ(3.5)) = ${log_gamma_val}')
```

### Error Function Example

```v
import vsl.fun

// Error function - common in statistics
x := 1.0
erf_val := fun.erf(x)
println('erf(1.0) = ${erf_val}')

// Complementary error function
erfc_val := fun.erfc(x)
println('erfc(1.0) = ${erfc_val}')

// Invert the error functions for a Gaussian-tail calculation
quantile := fun.erf_inv(0.95)
tail := fun.erfc_inv(1e-12)
scaled_tail := fun.erfcx(10.0)
println('erf inverse = ${quantile}, erfc tail inverse = ${tail}')
println('scaled complementary tail = ${scaled_tail}')
```

### Interpolation Example

```v
import vsl.fun

// Data points for interpolation
x_data := [0.0, 1.0, 2.0, 3.0]
y_data := [1.0, 4.0, 9.0, 16.0]

// Create cubic interpolator
mut interp := fun.InterpCubic.new()
interp.fit_4points(x_data[0], y_data[0], x_data[1], y_data[1], x_data[2], y_data[2], x_data[3],
	y_data[3])!

// Evaluate at intermediate point
x_new := 1.5
y_new := interp.f(x_new)
println('Interpolated value at x=1.5: ${y_new}')
```

## 🔬 Mathematical Background

### Bessel Function Background
Bessel functions arise in solving Laplace's equation in cylindrical coordinates. They appear in:
- Wave propagation problems
- Heat conduction in cylinders
- Quantum mechanics (radial wave functions)
- Electromagnetic field problems

### Gamma Function Background
The gamma function extends the factorial to real and complex numbers:
- Γ(n) = (n-1)! for positive integers
- Used in probability distributions
- Appears in many integrals and series

### Error Function Background
Related to the Gaussian distribution:
- erf(x) = (2/√π) ∫₀ˣ e^(-t²) dt
- Fundamental in statistics and probability
- Used in diffusion processes

## 🎯 Examples

See these examples for practical applications:
- `prime_factorization` - Uses gamma function properties
- `data_analysis_example` - Statistical functions
- `noise_*` examples - Error functions in random processes

## 🔧 Performance Notes

- **Table-based functions**: Some functions use precomputed tables for speed
- **Asymptotic expansions**: Used for large arguments
- **Continued fractions**: Employed for intermediate ranges
- **Error handling**: Graceful handling of domain errors

## 🐛 Current Limitations

- Cylindrical J, Y, I, and K support integer orders; J and I additionally
  support real non-negative orders through `bessel_jv` / `bessel_iv`. Spherical
  `j_n` and `y_n` are available for non-negative integer orders. Fractional
  Y and K orders remain tracked in
  [issue #541](https://github.com/vlang-science/vsl/issues/541).
- Bessel functions do not expose error estimates; see
  [issue #543](https://github.com/vlang-science/vsl/issues/543).
- Extended-precision variants are not available.

## 📚 API Reference

### Core Functions

**Bessel Functions:**
- `bessel_jn(n, x)` - Bessel function of the first kind
- `bessel_yn(n, x)` - Bessel function of the second kind
- `bessel_in(n, x)` - Modified Bessel function of the first kind
- `bessel_kn(n, x)` - Modified Bessel function of the second kind

**Gamma Functions:**
- `gamma(x)` - Gamma function
- `log_gamma(x)` - Logarithm of gamma function
- `digamma(x)` - Digamma function (ψ function)

**Error Functions:**
- `erf(x)` - Error function
- `erfc(x)` - Complementary error function
- `erf_inv(x)` - Inverse error function for `[-1, 1]`; infinities at endpoints.
- `erfc_inv(x)` - Inverse complementary error function for `[0, 2]`;
  infinities at endpoints.
- `erfcx(x)` - Scaled complementary error function; positive tails remain
  finite for large finite inputs.

**Elliptic integrals and Jacobi functions** (parameter convention `m = k^2`,
all APIs return errors for invalid or singular inputs):
- `ellipk(m)` - Complete elliptic integral of the first kind K(m).
- `ellipe(m)` - Complete elliptic integral of the second kind E(m); `ellipe(1) = 1`.
- `ellippi(n, m)` - Complete elliptic integral of the third kind Pi(n, m).
- `ellipf(phi, m)` - Incomplete first kind F(phi, m), odd in `phi`.
- `ellipe_inc(phi, m)` - Incomplete second kind E(phi, m).
- `ellippi_inc(n, phi, m)` - Incomplete third kind Pi(n, phi, m).
- `ellipj(u, m)` - Jacobi `sn`, `cn`, `dn` as `JacobiValues`, with quarter-period
  transformations and the `m = 0, 1` limits.

Complete K and E use the arithmetic-geometric mean; incomplete integrals use
adaptive Simpson with a `1e-14` target. Amplitudes beyond `pi` are reduced by
whole periods with the matching complete-integral contribution. Values near
`m = 1` converge slowly for the incomplete integrals. `ellipj` is exact at
`m = 0` via `sin`/`cos` and reports an error when `|u|` is too large for an
accurate period reduction instead of returning a silently wrong value. See the
[pendulum example](../examples/elliptic_pendulum/README.md).

## 🔗 References

- Abramowitz & Stegun: "Handbook of Mathematical Functions"
- NIST Digital Library of Mathematical Functions
- Numerical Recipes in Scientific Computing

---

For more special functions, see the [VSL documentation](https://vlang-science.github.io/vsl) and [examples directory](../examples/).
