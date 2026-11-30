module poly

import math

// Interpolator is the common contract for tabulated-data interpolation.
// Implementations never extrapolate outside the sample range.
pub interface Interpolator {
	eval(x f64) !f64
	derivative(x f64) !f64
	integral(a f64, b f64) !f64
}

// SplineBoundary selects the end conditions used when fitting a CubicSpline.
pub enum SplineBoundary {
	natural
	clamped
	periodic
}

fn check_knots(x []f64, y []f64) ! {
	if x.len != y.len || x.len < 2 {
		return error('poly.interpolate: x and y must have equal length of at least two')
	}
	for i, value in x {
		if math.is_nan(value) || math.is_inf(value, 0) || math.is_nan(y[i])
			|| math.is_inf(y[i], 0) {
			return error('poly.interpolate: knots must be finite')
		}
		if i > 0 && value <= x[i - 1] {
			return error('poly.interpolate: x values must be strictly increasing')
		}
	}
}

fn find_interval(x []f64, target f64) !int {
	// NaN compares false against every bound, so it needs an explicit check.
	if math.is_nan(target) || target < x[0] || target > x[x.len - 1] {
		return error('poly.interpolate: evaluation point is outside the sample range')
	}
	mut low := 0
	mut high := x.len - 1
	for low < high {
		mid := (low + high + 1) / 2
		if x[mid] <= target {
			low = mid
		} else {
			high = mid - 1
		}
	}
	if low == x.len - 1 {
		low--
	}
	return low
}

// thomas_solve solves a tridiagonal system in O(n). Each row is normalized by
// its own largest coefficient, so the 1e-12 pivot test is relative to the
// system's scale and tiny knot spacings remain solvable. lower[0] and
// upper[n-1] are ignored.
fn thomas_solve(lower []f64, diag []f64, upper []f64, rhs []f64) ![]f64 {
	n := diag.len
	mut l := lower.clone()
	mut d := diag.clone()
	mut u := upper.clone()
	mut b := rhs.clone()
	for i in 0 .. n {
		mut row_scale := math.abs(d[i])
		if i > 0 && math.abs(l[i]) > row_scale {
			row_scale = math.abs(l[i])
		}
		if i < n - 1 && math.abs(u[i]) > row_scale {
			row_scale = math.abs(u[i])
		}
		// The RHS is deliberately excluded: a large RHS must not shrink the
		// coefficient pivots below the relative singularity threshold.
		if row_scale == 0.0 {
			return error('poly.interpolate: spline system is singular')
		}
		l[i] /= row_scale
		d[i] /= row_scale
		u[i] /= row_scale
		b[i] /= row_scale
	}
	for i in 1 .. n {
		if math.abs(d[i - 1]) < 1e-12 {
			return error('poly.interpolate: spline system is singular')
		}
		factor := l[i] / d[i - 1]
		d[i] -= factor * u[i - 1]
		b[i] -= factor * b[i - 1]
	}
	for value in d {
		if math.abs(value) < 1e-12 {
			return error('poly.interpolate: spline system is singular')
		}
	}
	mut solution := []f64{len: n}
	solution[n - 1] = b[n - 1] / d[n - 1]
	for i := n - 2; i >= 0; i-- {
		solution[i] = (b[i] - u[i] * solution[i + 1]) / d[i]
	}
	return solution
}

// LinearInterpolator connects samples with straight segments.
pub struct LinearInterpolator {
pub:
	x []f64
	y []f64
}

// LinearInterpolator.new validates strictly increasing finite knots.
pub fn LinearInterpolator.new(x []f64, y []f64) !LinearInterpolator {
	check_knots(x, y) or {
		return err
	}
	return LinearInterpolator{ x: x.clone(), y: y.clone() }
}

fn linear_partial_integral(model &LinearInterpolator, index int, t f64) f64 {
	h := model.x[index + 1] - model.x[index]
	return h * (model.y[index] * t + 0.5 * (model.y[index + 1] - model.y[index]) * t * t)
}

// eval returns the linearly interpolated value at x.
pub fn (model &LinearInterpolator) eval(x f64) !f64 {
	i := find_interval(model.x, x) or {
		return err
	}
	h := model.x[i + 1] - model.x[i]
	t := (x - model.x[i]) / h
	return model.y[i] * (1.0 - t) + model.y[i + 1] * t
}

// derivative returns the constant slope of the segment containing x.
pub fn (model &LinearInterpolator) derivative(x f64) !f64 {
	return model.derivative_on(x)
}

// derivative_on returns the constant slope of the segment containing x.
pub fn (model &LinearInterpolator) derivative_on(x f64) !f64 {
	i := find_interval(model.x, x) or {
		return err
	}
	return (model.y[i + 1] - model.y[i]) / (model.x[i + 1] - model.x[i])
}

// integral returns the exact definite integral over [a, b]; bounds may be
// reversed, in which case the negated forward integral is returned.
pub fn (model &LinearInterpolator) integral(a f64, b f64) !f64 {
	if b < a {
		return -(model.integral(b, a) or { return err })
	}
	left_index := find_interval(model.x, a) or {
		return error('poly.interpolate: integration bounds are outside the sample range')
	}
	right_index := find_interval(model.x, b) or {
		return error('poly.interpolate: integration bounds are outside the sample range')
	}
	left_t := (a - model.x[left_index]) / (model.x[left_index + 1] - model.x[left_index])
	right_t := (b - model.x[right_index]) / (model.x[right_index + 1] - model.x[right_index])
	if left_index == right_index {
		return linear_partial_integral(model, left_index, right_t) -
			linear_partial_integral(model, left_index, left_t)
	}
	mut total := linear_partial_integral(model, left_index, 1.0) -
		linear_partial_integral(model, left_index, left_t)
	for index in left_index + 1 .. right_index {
		total += linear_partial_integral(model, index, 1.0)
	}
	total += linear_partial_integral(model, right_index, right_t)
	return total
}

fn spline_interval_value(model &CubicSpline, value f64, order int) !f64 {
	i := find_interval(model.x, value) or {
		return err
	}
	h := model.x[i + 1] - model.x[i]
	t := (value - model.x[i]) / h
	a := 1.0 - t
	if order == 0 {
		return a * model.y[i] + t * model.y[i + 1] + h * h / 6.0 *
			((a * a * a - a) * model.second[i] + (t * t * t - t) * model.second[i + 1])
	}
	slope := (model.y[i + 1] - model.y[i]) / h
	return slope + h / 6.0 * ((1.0 - 3.0 * a * a) * model.second[i] +
		(3.0 * t * t - 1.0) * model.second[i + 1])
}

// CubicSpline is a C2 spline with natural, clamped, or periodic boundaries.
pub struct CubicSpline {
pub:
	x        []f64
	y        []f64
	boundary SplineBoundary
pub mut:
	second []f64
}

fn cubic_periodic_second(h []f64, secant []f64) ![]f64 {
	m := h.len
	if m == 2 {
		// Both wrap-around terms hit the same off-diagonal entry; solve the
		// resulting 2x2 system directly.
		width := h[0] + h[1]
		mut a := [[f64(2.0 * width), width], [width, 2.0 * width]]
		mut b := [f64(6.0 * (secant[0] - secant[1])), 6.0 * (secant[1] - secant[0])]
		for row in 0 .. 2 {
			mut scale := math.abs(a[row][0])
			if math.abs(a[row][1]) > scale {
				scale = math.abs(a[row][1])
			}
			if math.abs(b[row]) > scale {
				scale = math.abs(b[row])
			}
			if scale == 0.0 {
				return error('poly.interpolate: spline system is singular')
			}
			a[row][0] /= scale
			a[row][1] /= scale
			b[row] /= scale
		}
		det := a[0][0] * a[1][1] - a[0][1] * a[1][0]
		if math.abs(det) < 1e-12 {
			return error('poly.interpolate: spline system is singular')
		}
		return [
			(b[0] * a[1][1] - a[0][1] * b[1]) / det,
			(a[0][0] * b[1] - b[0] * a[1][0]) / det,
		]
	}
	// A cyclic tridiagonal matrix is T + alpha * u u^T, where u has ones at
	// both ends. T is tridiagonal with the wrap-around contributions removed
	// from its end diagonals. Sherman-Morrison then solves it in O(n).
	alpha := h[m - 1]
	mut lower := []f64{len: m, init: 0.0}
	mut diag := []f64{len: m, init: 0.0}
	mut upper := []f64{len: m, init: 0.0}
	mut rhs := []f64{len: m, init: 0.0}
	mut u := []f64{len: m, init: 0.0}
	u[0] = 1.0
	u[m - 1] = 1.0
	for i in 0 .. m {
		previous := (i - 1 + m) % m
		if i == 0 {
			diag[i] = 2.0 * (h[m - 1] + h[0]) - alpha
		} else if i == m - 1 {
			diag[i] = 2.0 * (h[m - 2] + h[m - 1]) - alpha
		} else {
			diag[i] = 2.0 * (h[i - 1] + h[i])
		}
		if i > 0 {
			lower[i] = h[i - 1]
		}
		if i < m - 1 {
			upper[i] = h[i]
		}
		rhs[i] = 6.0 * (secant[i] - secant[previous])
	}
	y := thomas_solve(lower, diag, upper, rhs) or {
		return err
	}
	z := thomas_solve(lower, diag, upper, u) or {
		return err
	}
	denominator := 1.0 + alpha * (z[0] + z[m - 1])
	if math.abs(denominator) < 1e-12 {
		return error('poly.interpolate: spline system is singular')
	}
	factor := alpha * (y[0] + y[m - 1]) / denominator
	mut result := []f64{len: m}
	for i in 0 .. m {
		// Sherman-Morrison subtracts the solved vector z, not the rank-one
		// seed u: x = y - z * (alpha * u^T y) / (1 + alpha * u^T z).
		result[i] = y[i] - z[i] * factor
	}
	result << result[0]
	return result
}

fn cubic_spline_second(x []f64, y []f64, boundary SplineBoundary, left_slope f64, right_slope f64) ![]f64 {
	n := x.len
	mut h := []f64{len: n - 1}
	mut secant := []f64{len: n - 1}
	for i in 0 .. n - 1 {
		h[i] = x[i + 1] - x[i]
		secant[i] = (y[i + 1] - y[i]) / h[i]
	}
	if boundary == .periodic && math.abs(y[0] - y[n - 1]) > 1e-10 {
		return error('poly.interpolate: periodic spline requires y[0] == y[last]')
	}
	if boundary == .periodic {
		return cubic_periodic_second(h, secant)
	}
	mut lower := []f64{len: n, init: 0.0}
	mut diag := []f64{len: n, init: 0.0}
	mut upper := []f64{len: n, init: 0.0}
	mut rhs := []f64{len: n, init: 0.0}
	if boundary == .natural {
		diag[0] = 1.0
		diag[n - 1] = 1.0
	} else {
		diag[0] = 2.0 * h[0]
		upper[0] = h[0]
		rhs[0] = 6.0 * (secant[0] - left_slope)
		diag[n - 1] = 2.0 * h[n - 2]
		lower[n - 1] = h[n - 2]
		rhs[n - 1] = 6.0 * (right_slope - secant[n - 2])
	}
	for i in 1 .. n - 1 {
		lower[i] = h[i - 1]
		diag[i] = 2.0 * (h[i - 1] + h[i])
		upper[i] = h[i]
		rhs[i] = 6.0 * (secant[i] - secant[i - 1])
	}
	return thomas_solve(lower, diag, upper, rhs)
}

// CubicSpline.new fits a spline. Clamped boundaries require finite endpoint
// slopes; other boundary types ignore them.
pub fn CubicSpline.new(x []f64, y []f64, boundary SplineBoundary, left_slope f64, right_slope f64) !CubicSpline {
	check_knots(x, y) or {
		return err
	}
	if boundary == .periodic && x.len < 3 {
		return error('poly.interpolate: periodic spline requires at least three samples')
	}
	if boundary == .clamped && (math.is_nan(left_slope) || math.is_inf(left_slope, 0)
		|| math.is_nan(right_slope) || math.is_inf(right_slope, 0)) {
		return error('poly.interpolate: clamped slopes must be finite')
	}
	second := cubic_spline_second(x, y, boundary, left_slope, right_slope) or {
		return err
	}
	return CubicSpline{
		x:        x.clone()
		y:        y.clone()
		boundary: boundary
		second:   second
	}
}

fn cubic_interval_integral(model &CubicSpline, index int, t f64) f64 {
	h := model.x[index + 1] - model.x[index]
	slope := (model.y[index + 1] - model.y[index]) / h
	return h * (model.y[index] * t + 0.5 * h * slope * t * t +
		h * h / 6.0 * ((-t * t + t * t * t - t * t * t * t / 4.0) * model.second[index] +
			(t * t * t * t / 4.0 - t * t / 2.0) * model.second[index + 1]))
}

// eval returns the cubic-spline value at x.
pub fn (model &CubicSpline) eval(x f64) !f64 {
	return spline_interval_value(model, x, 0)
}

// derivative returns the cubic-spline first derivative at x.
pub fn (model &CubicSpline) derivative(x f64) !f64 {
	return spline_interval_value(model, x, 1)
}

// integral returns the exact definite integral over [a, b]; bounds may be
// reversed, in which case the negated forward integral is returned.
pub fn (model &CubicSpline) integral(a f64, b f64) !f64 {
	if b < a {
		return -(model.integral(b, a) or { return err })
	}
	left_index := find_interval(model.x, a) or {
		return error('poly.interpolate: integration bounds are outside the sample range')
	}
	right_index := find_interval(model.x, b) or {
		return error('poly.interpolate: integration bounds are outside the sample range')
	}
	left_t := (a - model.x[left_index]) / (model.x[left_index + 1] - model.x[left_index])
	right_t := (b - model.x[right_index]) / (model.x[right_index + 1] - model.x[right_index])
	if left_index == right_index {
		return cubic_interval_integral(model, left_index, right_t) -
			cubic_interval_integral(model, left_index, left_t)
	}
	mut total := cubic_interval_integral(model, left_index, 1.0) -
		cubic_interval_integral(model, left_index, left_t)
	for index in left_index + 1 .. right_index {
		total += cubic_interval_integral(model, index, 1.0)
	}
	total += cubic_interval_integral(model, right_index, right_t)
	return total
}

// PchipInterpolator uses Fritsch-Carlson slopes to preserve monotonicity and
// avoid overshoot around local extrema.
pub struct PchipInterpolator {
pub:
	x []f64
	y []f64
mut:
	slopes []f64
}

fn pchip_endpoint(h0 f64, h1 f64, d0 f64, d1 f64) f64 {
	value := ((2.0 * h0 + h1) * d0 - h0 * d1) / (h0 + h1)
	if value == 0.0 || d0 == 0.0 || (value < 0.0) != (d0 < 0.0) {
		return 0.0
	}
	if d1 != 0.0 && (d0 < 0.0) != (d1 < 0.0) && math.abs(value) > 3.0 * math.abs(d0) {
		return 3.0 * d0
	}
	return value
}

// PchipInterpolator.new validates knots and computes shape-preserving slopes.
pub fn PchipInterpolator.new(x []f64, y []f64) !PchipInterpolator {
	check_knots(x, y) or {
		return err
	}
	n := x.len
	mut h := []f64{len: n - 1}
	mut secant := []f64{len: n - 1}
	for i in 0 .. n - 1 {
		h[i] = x[i + 1] - x[i]
		secant[i] = (y[i + 1] - y[i]) / h[i]
	}
	mut slopes := []f64{len: n}
	if n == 2 {
		slopes[0] = secant[0]
		slopes[1] = secant[0]
	} else {
		slopes[0] = pchip_endpoint(h[0], h[1], secant[0], secant[1])
		slopes[n - 1] = pchip_endpoint(h[n - 2], h[n - 3], secant[n - 2], secant[n - 3])
	}
	for i in 1 .. n - 1 {
		if secant[i - 1] == 0.0 || secant[i] == 0.0 || (secant[i - 1] < 0.0) != (secant[i] < 0.0) {
			slopes[i] = 0.0
		} else {
			w1 := 2.0 * h[i] + h[i - 1]
			w2 := h[i] + 2.0 * h[i - 1]
			slopes[i] = (w1 + w2) / (w1 / secant[i - 1] + w2 / secant[i])
		}
	}
	return PchipInterpolator{ x: x.clone(), y: y.clone(), slopes: slopes }
}

fn pchip_interval_integral(model &PchipInterpolator, index int, t f64) f64 {
	h := model.x[index + 1] - model.x[index]
	t2 := t * t
	t3 := t2 * t
	t4 := t3 * t
	return h * ((t4 / 2.0 - t3 + t) * model.y[index] +
		h * (t4 / 4.0 - 2.0 * t3 / 3.0 + t2 / 2.0) * model.slopes[index] +
		(-t4 / 2.0 + t3) * model.y[index + 1] +
		h * (t4 / 4.0 - t3 / 3.0) * model.slopes[index + 1])
}

// eval returns the PCHIP value at x.
pub fn (model &PchipInterpolator) eval(x f64) !f64 {
	i := find_interval(model.x, x) or {
		return err
	}
	h := model.x[i + 1] - model.x[i]
	t := (x - model.x[i]) / h
	t2 := t * t
	t3 := t2 * t
	value := (2.0 * t3 - 3.0 * t2 + 1.0) * model.y[i] +
		(t3 - 2.0 * t2 + t) * h * model.slopes[i] +
		(-2.0 * t3 + 3.0 * t2) * model.y[i + 1] +
		(t3 - t2) * h * model.slopes[i + 1]
	return value
}

// derivative returns the PCHIP first derivative at x.
pub fn (model &PchipInterpolator) derivative(x f64) !f64 {
	i := find_interval(model.x, x) or {
		return err
	}
	h := model.x[i + 1] - model.x[i]
	t := (x - model.x[i]) / h
	t2 := t * t
	value := ((6.0 * t2 - 6.0 * t) * model.y[i] +
		(3.0 * t2 - 4.0 * t + 1.0) * h * model.slopes[i] +
		(-6.0 * t2 + 6.0 * t) * model.y[i + 1] +
		(3.0 * t2 - 2.0 * t) * h * model.slopes[i + 1]) / h
	return value
}

// integral returns the exact definite integral over [a, b]; bounds may be
// reversed, in which case the negated forward integral is returned.
pub fn (model &PchipInterpolator) integral(a f64, b f64) !f64 {
	if b < a {
		return -(model.integral(b, a) or { return err })
	}
	left_index := find_interval(model.x, a) or {
		return error('poly.interpolate: integration bounds are outside the sample range')
	}
	right_index := find_interval(model.x, b) or {
		return error('poly.interpolate: integration bounds are outside the sample range')
	}
	left_t := (a - model.x[left_index]) / (model.x[left_index + 1] - model.x[left_index])
	right_t := (b - model.x[right_index]) / (model.x[right_index + 1] - model.x[right_index])
	if left_index == right_index {
		return pchip_interval_integral(model, left_index, right_t) -
			pchip_interval_integral(model, left_index, left_t)
	}
	mut total := pchip_interval_integral(model, left_index, 1.0) -
		pchip_interval_integral(model, left_index, left_t)
	for index in left_index + 1 .. right_index {
		total += pchip_interval_integral(model, index, 1.0)
	}
	total += pchip_interval_integral(model, right_index, right_t)
	return total
}
