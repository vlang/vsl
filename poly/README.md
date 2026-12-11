# Polynomials

This chapter describes functions for evaluating and solving polynomials. There are routines
for finding real and complex roots of quadratic and cubic equations using analytic methods.
An iterative polynomial solver is also available for finding the roots of general polynomials
with real coefficients (of any order). The functions are declared in the module `vsl.poly`.

## Polynomial Evaluation

```v ignore
fn eval(c []f64, x f64) f64
```

The functions described here evaluate the polynomial

```console
P(x) = c[0] + c[1] x + c[2] x^2 + . . . + c[len-1] x^(len-1)
```

using Horner's method for stability.

## B-Splines

`BSplineCurve` evaluates non-rational B-spline curves from a degree, a
non-decreasing knot vector, and control points. Its parameter domain is
`[knots[degree], knots[control_points.len]]`. The knot vector length must equal
`control_points.len + degree + 1`, and every control point must have the same
dimension.

```v
import vsl.poly

curve := poly.new_bspline_curve(2,
	[0.0, 0.0, 0.0, 1.0, 1.0, 1.0],
	[[0.0, 0.0], [1.0, 2.0], [2.0, 0.0]])!
point := curve.evaluate(0.5)!
basis := poly.bspline_basis(2, [0.0, 0.0, 0.0, 1.0, 1.0, 1.0], 1, 0.5)!
refined := curve.insert_knot(0.5)!
println('point=${point}, middle basis=${basis}, refined knots=${refined.knots}')
```

`insert_knot` returns a refined curve with the same shape. Basis values outside
the parameter domain are zero. Curve evaluation outside the domain returns an
error. See [`bspline_test.v`](./bspline_test.v) for reference values.

## Examples

- [`polynomial_roots`](./examples/polynomial_roots/) solves quadratic and cubic equations.
- [`bspline_curve`](./examples/bspline_curve/) samples and refines a B-spline curve.

## Interpolation of tabulated data

`vsl.poly` also provides `LinearInterpolator`, `CubicSpline`,
`PchipInterpolator`, and `PolynomialInterpolator` for tabulated data. All four
share the `Interpolator` interface:

```v ignore
pub interface Interpolator {
	eval(x f64) !f64
	derivative(x f64) !f64
	integral(a f64, b f64) !f64
}
```

Every implementation requires finite, strictly increasing `x` values and a
matching `y` slice of length at least two. Evaluation and integration outside
`[x[0], x[last]]` return an error; extrapolation is intentionally not
supported, including NaN queries. Integrals are analytic, not numerical
quadrature.

`LinearInterpolator` uses straight segments, with `derivative` returning the
slope of the segment containing the query point. `CubicSpline` supports
`SplineBoundary.natural`, `.clamped`, and `.periodic` end conditions; clamped
fits take explicit endpoint slopes, and periodic fits require
`y[0] == y[last]`. Its tridiagonal system is solved in O(n) time with a
scale-relative singularity check (periodic systems use Sherman-Morrison).
`PchipInterpolator` uses Fritsch-Carlson slopes to preserve monotonicity and
avoid overshoot around local extrema. `PolynomialInterpolator` fits the single
Lagrange polynomial through every knot and evaluates it in barycentric form
(weights are computed in log space), with the exact derivative and integral of
that polynomial; high knot counts or wide ranges can make the expanded
monomial integral ill-conditioned even though evaluation stays stable.

```v
import vsl.poly

x := [f64(0.0), 1.0, 2.0, 3.0]
y := [f64(0.0), 1.0, 4.0, 9.0]
mut curve := poly.CubicSpline.new(x, y, .natural, 0.0, 0.0)!
value := curve.eval(0.5)!
slope := curve.derivative(0.5)!
area := curve.integral(0.0, 3.0)!
println('value=${value}, slope=${slope}, area=${area}')
```

See the [interpolation methods example](../examples/interpolate_methods/README.md).

## 2D Regular Grid Interpolation

`RegularGridInterpolator2D` (`poly/grid_interpolate.v`) interpolates tabulated
values `values[i][j]` over strictly increasing finite 1D coordinate axes `x`
and `y` (each of length at least 2):

- `GridInterpolationMethod2D.bilinear`: piecewise bilinear interpolation and
  analytic cell partial derivatives.
- `GridInterpolationMethod2D.bicubic`: precomputed $C^2$ tensor-product natural
  cubic spline (matching `CubicSpline` with `.natural` boundaries along grid
  lines) with $O(\log n_x + \log n_y)$ evaluation and continuous partial
  derivatives via `gradient(x, y)`.
- `GridBoundsMode`: `.error_out_of_bounds` (default, rejects queries outside
  `[x[0], x[last]] x [y[0], y[last]]`) or `.clamp` (clamps finite queries to
  the domain boundary while still rejecting `NaN`/`Inf`).

```v
import vsl.poly

x := [f64(0.0), 1.0, 2.0]
y := [f64(0.0), 1.0, 2.0]
values := [
	[f64(0.0), 1.0, 4.0],
	[f64(1.0), 2.0, 5.0],
	[f64(4.0), 5.0, 8.0],
]
interp := poly.RegularGridInterpolator2D.new(x, y, values,
	method:      .bicubic
	bounds_mode: .error_out_of_bounds
)!
val := interp.eval(0.5, 1.5)!
gx, gy := interp.gradient(0.5, 1.5)!
println('val=${val}, grad=(${gx}, ${gy})')
```

```v ignore
fn eval_derivs(c []f64, x f64, lenres u64) []f64
```

This function evaluates a polynomial and its derivatives, storing the results in the array
`res` of size `lenres`. The output array contains the values of `d^k P(x)/d x^k` for the
specified value of `x`, starting with `k = 0`.

## Quadratic Equations

```v ignore
fn solve_quadratic(a f64, b f64, c f64) []f64
```

This function finds the real roots of the quadratic equation,

```console
a x^2 + b x + c = 0
```

The number of real roots (either zero, one or two) is returned, and their locations are
returned as `[ x0, x1 ]`. If no real roots are found then `[]` is returned. If one real root
is found (i.e. if `a=0`) then it is returned as `[ x0 ]`. When two real roots are found they
are returned as `[ x0, x1 ]` in ascending order. The case of coincident roots is not considered
special. For example `(x-1)^2=0` will have two roots, which happen to have exactly equal values.

The number of roots found depends on the sign of the discriminant `b^2 - 4 a c`. This will
be subject to rounding and cancellation errors when computed in double precision, and will
also be subject to errors if the coefficients of the polynomial are inexact. These errors may
cause a discrete change in the number of roots. However, for polynomials with small integer
coefficients the discriminant can always be computed exactly.

## Cubic Equations

```v ignore
fn solve_cubic(a f64, b f64, c f64) []f64
```

This function finds the real roots of the cubic equation,

```console
x^3 + a x^2 + b x + c = 0
```

with a leading coefficient of unity. The number of real roots (either one or three) is
returned, and their locations are returned as `[ x0, x1, x2 ]`. If one real root is found
then only `[ x0 ]` is returned. When three real roots are found they are returned as
`[ x0, x1, x2 ]` in ascending order. The case of coincident roots is not considered special.
For example, the equation `(x-1)^3=0` will have three roots with exactly equal values. As
in the quadratic case, finite precision may cause equal or closely-spaced real roots to move
off the real axis into the complex plane, leading to a discrete change in the number of real roots.

## Companion Matrix

```v ignore
fn companion_matrix(a []f64) [][]f64
```

Creates a companion matrix for the polynomial

```console
P(x) = a_n * x^n + a_{n-1} * x^{n-1} + ... + a_1 * x + a_0
```

The companion matrix `C` is defined as:

```
[0 0 0 ... 0 -a_0/a_n]
[1 0 0 ... 0 -a_1/a_n]
[0 1 0 ... 0 -a_2/a_n]
[. . . ... . ........]
[0 0 0 ... 1 -a_{n-1}/a_n]
```

## Balanced Companion Matrix

```v ignore
fn balance_companion_matrix(cm [][]f64) [][]f64
```

Balances a companion matrix `C` to improve numerical stability. It uses an iterative scaling
process to make the row and column norms as close to each other as possible. The output is
a balanced matrix `B` such that `D^(-1)CD = B`, where `D` is a diagonal matrix.

## Polynomial Operations

```v ignore
fn add(a []f64, b []f64) []f64
```

Adds two polynomials:

```console
(a_n * x^n + ... + a_0) + (b_m * x^m + ... + b_0)
```

Returns the result as `[a_0 + b_0, a_1 + b_1, ..., a_k + b_k ...]`.

```v ignore
fn subtract(a []f64, b []f64) []f64
```

Subtracts two polynomials:

```console
(a_n * x^n + ... + a_0) - (b_m * x^m + ... + b_0)
```

Returns the result as `[a_0 - b_0, a_1 - b_1, ..., a_k - b_k, ...]`.

```v ignore
fn multiply(a []f64, b []f64) []f64
```

Multiplies two polynomials:

```console
(a_n * x^n + ... + a_0) * (b_m * x^m + ... + b_0)
```

Returns the result as `[c_0, c_1, ..., c_{n+m}]` where `c_k = ∑_{i+j=k} a_i * b_j`.

```v ignore
fn divide(a []f64, b []f64) ([]f64, []f64)
```

Divides two polynomials:

```console
(a_n * x^n + ... + a_0) / (b_m * x^m + ... + b_0)
```

Uses polynomial long division algorithm. Returns `(q, r)` where `q` is the quotient and `r`
is the remainder such that `a(x) = b(x) * q(x) + r(x)` and `degree(r) < degree(b)`.

## Polynomial Degree and Coefficient Sums

```v ignore
fn degree(c []f64) int
```

This function returns the degree of the given polynomial.
The polynomial is represented by the array `c`:

```console
P(x) = c[0] + c[1] x + c[2] x^2 + ... + c[n] x^n
```

The function returns the index of the highest non-zero term.

```v ignore
fn sum_odd_coeffs(c []f64) f64
```

This function calculates the sum of the coefficients at odd indices
in the given polynomial. The polynomial is represented by the array `c`:

```console
P(x) = c[0] + c[1] x + c[2] x^2 + ... + c[n] x^n
```

The function returns the sum of coefficients `c[1]`, `c[3]`, `c[5]`, etc.

```v ignore
fn sum_even_coeffs(c []f64) f64
```

This function calculates the sum of the coefficients at even indices
in the given polynomial. The polynomial is represented by the array `c`:

```console
P(x) = c[0] + c[1] x + c[2] x^2 + ... + c[n] x^n
```

The function returns the sum of coefficients `c[0]`, `c[2]`, `c[4]`, etc.
