# Special Functions (fun) Module

The `vsl.fun` module provides a comprehensive collection of special mathematical
functions commonly used in scientific computing, engineering, and mathematical
analysis.

## 🚀 Features

### Bessel Functions
- Cylindrical J, Y, I, and K functions support integer orders, including
  common order-zero and order-one variants.
- Real-order cylindrical functions `bessel_jv`, `bessel_yv`, `bessel_iv`, and
  `bessel_kv` accept non-integer orders (`nu >= 0`) for [issue #541](https://github.com/vlang/vsl/issues/541).
  Integer orders delegate to the integer implementations. `bessel_kv` is
  accurate to about 1e-8 for large `x` with `nu^2 < x/2` and to about 1e-6 for
  `x <= 12`; for moderate `x` with `nu` comparable to `sqrt(x)` the order
  relation can lose most significant digits.
- Spherical `j_n` and `y_n` functions support non-negative integer orders, and
  `spherical_bessel_in`/`spherical_bessel_kn` add the modified spherical
  functions `i_n`/`k_n` (DLMF 10.49.13 normalization, `k_0(x) = (pi/2) e^-x / x`).

### Gamma Functions
- **Gamma Function**: Γ(x) and related functions
- **Log Gamma**: Numerically stable logarithmic form
- **Complex Gamma**: Support for complex arguments
- **Digamma Function**: Ψ(x) - logarithmic derivative of gamma

### Error Functions
- **Error Function**: erf(x) and complementary erfc(x)
- Inverse error functions `erf_inv(x)` and `erfc_inv(x)` handle finite domains,
  endpoints, and tails.
- The scaled complementary error function `erfcx(x)` uses a positive-tail
  expansion to avoid overflow and underflow. It returns zero at positive
  infinity and may overflow for sufficiently negative finite inputs.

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

// Real (non-integer) cylindrical orders.
real_order := fun.bessel_jv(2.5, x)
println('J_2.5(2.5) = ${real_order}')

// Modified spherical Bessel functions i_n and k_n.
spherical_i := fun.spherical_bessel_in(2, x)
spherical_k := fun.spherical_bessel_kn(2, x)
println('i_2(2.5) = ${spherical_i}; k_2(2.5) = ${spherical_k}')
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

- Cylindrical Bessel functions currently support integer orders. Spherical
  `j_n` and `y_n` are available for non-negative integer orders; fractional-order
  cylindrical families are tracked in [issue #541](https://github.com/vlang/vsl/issues/541).
- Bessel functions do not expose error estimates; see
  [issue #543](https://github.com/vlang/vsl/issues/543).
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

## 🔗 References

- Abramowitz & Stegun: "Handbook of Mathematical Functions"
- NIST Digital Library of Mathematical Functions
- Numerical Recipes in Scientific Computing

---

For more special functions, see the [VSL documentation](https://vlang.github.io/vsl) and [examples directory](../examples/).
