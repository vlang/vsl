# `vsl.interpolate`

Reusable interpolation for tabulated data. All interpolators share the
`Interpolator` interface:

```v ignore
pub interface Interpolator {
	eval(x f64) !f64
	derivative(x f64) !f64
	integral(a f64, b f64) !f64
}
```

Every implementation requires finite, strictly increasing `x` values and a
matching `y` slice of length at least two. Evaluation and integration outside
`[x[0], x[last]]` return an error: extrapolation is intentionally not
supported. Integrals are analytic, not numerical quadrature.

## LinearInterpolator

Piecewise-linear interpolation. `derivative` returns the slope of the segment
containing the query point, with the left/right segment chosen at a knot.

## CubicSpline

C2 cubic splines with `SplineBoundary.natural`, `.clamped`, or `.periodic`.
Clamped fits take explicit endpoint slopes. Periodic fits require
`y[0] == y[last]` and treat the final sample as the repeat of the first.
The second derivatives are solved from the tridiagonal system with a small
pivoted dense solver.

## PchipInterpolator

Fritsch-Carlson shape-preserving cubic Hermite interpolation. It does not
overshoot monotone data and sets the slope to zero at a local extremum.

```v
import vsl.interpolate

x := [f64(0.0), 1.0, 2.0, 3.0]
y := [f64(0.0), 1.0, 4.0, 9.0]
mut curve := interpolate.CubicSpline.new(x, y, .natural, 0.0, 0.0)!
value := curve.eval(0.5)!
slope := curve.derivative(0.5)!
area := curve.integral(0.0, 3.0)!
println('value=${value}, slope=${slope}, area=${area}')
```

See the [interpolation methods example](../examples/interpolate_methods/README.md).
