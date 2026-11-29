module interpolate

import math

// Interpolator is the common contract for tabulated-data interpolation.
// Implementations never extrapolate outside the sample range.
pub interface Interpolator {
	eval(x f64) !f64
	derivative(x f64) !f64
	integral(a f64, b f64) !f64
}

pub enum SplineBoundary {
	natural
	clamped
	periodic
}

fn check_knots(x []f64, y []f64) ! {
	if x.len != y.len || x.len < 2 {
		return error('interpolate: x and y must have equal length of at least two')
	}
	for i, value in x {
		if math.is_nan(value) || math.is_inf(value, 0) || math.is_nan(y[i])
			|| math.is_inf(y[i], 0) {
			return error('interpolate: knots must be finite')
		}
		if i > 0 && value <= x[i - 1] {
			return error('interpolate: x values must be strictly increasing')
		}
	}
}

fn find_interval(x []f64, target f64) !int {
	if target < x[0] || target > x[x.len - 1] {
		return error('interpolate: evaluation point is outside the sample range')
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

fn solve_dense(matrix [][]f64, rhs []f64) ![]f64 {
	n := rhs.len
	mut a := matrix.clone()
	mut b := rhs.clone()
	// Normalise each row by its largest entry so the singularity threshold is
	// relative to the system's own scale. A valid spline over very small knot
	// spacings otherwise has pivots below any fixed absolute threshold.
	for row in 0 .. n {
		mut scale := 0.0
		for entry in a[row] {
			magnitude := math.abs(entry)
			if magnitude > scale {
				scale = magnitude
			}
		}
		if scale > 0.0 {
			for column in 0 .. n {
				a[row][column] /= scale
			}
			b[row] /= scale
		}
	}
	for column in 0 .. n {
		mut pivot := column
		for row in column + 1 .. n {
			if math.abs(a[row][column]) > math.abs(a[pivot][column]) {
				pivot = row
			}
		}
		if math.abs(a[pivot][column]) < 1e-12 {
			return error('interpolate: spline system is singular')
		}
		if pivot != column {
			tmp_row := a[pivot]
			a[pivot] = a[column]
			a[column] = tmp_row
			tmp_value := b[pivot]
			b[pivot] = b[column]
			b[column] = tmp_value
		}
		for row in column + 1 .. n {
			factor := a[row][column] / a[column][column]
			a[row][column] = 0.0
			for j in column + 1 .. n {
				a[row][j] -= factor * a[column][j]
			}
			b[row] -= factor * b[column]
		}
	}
	mut solution := []f64{len: n}
	for i := n - 1; i >= 0; i-- {
		mut total := b[i]
		for j in i + 1 .. n {
			total -= a[i][j] * solution[j]
		}
		solution[i] = total / a[i][i]
	}
	return solution
}

// LinearInterpolator connects samples with straight segments.
pub struct LinearInterpolator {
pub:
	x []f64
	y []f64
mut:
	cumulative []f64
}

// LinearInterpolator.new validates strictly increasing finite knots.
pub fn LinearInterpolator.new(x []f64, y []f64) !LinearInterpolator {
	check_knots(x, y) or {
		return err
	}
	mut cumulative := []f64{len: x.len}
	for i in 0 .. x.len - 1 {
		h := x[i + 1] - x[i]
		cumulative[i + 1] = cumulative[i] + 0.5 * h * (y[i] + y[i + 1])
	}
	return LinearInterpolator{ x: x.clone(), y: y.clone(), cumulative: cumulative }
}

fn linear_partial_integral(model &LinearInterpolator, index int, t f64) f64 {
	h := model.x[index + 1] - model.x[index]
	return h * (model.y[index] * t + 0.5 * (model.y[index + 1] - model.y[index]) * t * t)
}

pub fn (model &LinearInterpolator) eval(x f64) !f64 {
	i := find_interval(model.x, x) or {
		return err
	}
	h := model.x[i + 1] - model.x[i]
	t := (x - model.x[i]) / h
	return model.y[i] * (1.0 - t) + model.y[i + 1] * t
}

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

pub fn (model &LinearInterpolator) integral(a f64, b f64) !f64 {
	if b < a {
		return -(model.integral(b, a) or { return err })
	}
	left_index := find_interval(model.x, a) or {
		return error('interpolate: integration bounds are outside the sample range')
	}
	right_index := find_interval(model.x, b) or {
		return error('interpolate: integration bounds are outside the sample range')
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

fn spline_interval_value(model &CubicSpline, value f64, order int) f64 {
	i := find_interval(model.x, value) or {
		return math.nan()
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
	second     []f64
	cumulative []f64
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
		return error('interpolate: periodic spline requires y[0] == y[last]')
	}

	count := if boundary == .periodic { n - 1 } else { n }
	mut matrix := [][]f64{len: count, init: []f64{len: count}}
	mut rhs := []f64{len: count}
	for i in 0 .. count {
		if boundary == .periodic {
			previous := (i - 1 + count) % count
			next := (i + 1) % count
			h_previous := h[previous]
			h_current := h[i]
			matrix[i][i] = 2.0 * (h_previous + h_current)
			matrix[i][previous] += h_previous
			matrix[i][next] += h_current
			rhs[i] = 6.0 * (secant[i] - secant[previous])
		} else if i == 0 || i == n - 1 {
			if boundary == .natural {
				matrix[i][i] = 1.0
			} else if i == 0 {
				matrix[i][0] = 2.0 * h[0]
				matrix[i][1] = h[0]
				rhs[i] = 6.0 * (secant[0] - left_slope)
			} else {
				matrix[i][n - 1] = 2.0 * h[n - 2]
				matrix[i][n - 2] = h[n - 2]
				rhs[i] = 6.0 * (right_slope - secant[n - 2])
			}
		} else {
			matrix[i][i - 1] = h[i - 1]
			matrix[i][i] = 2.0 * (h[i - 1] + h[i])
			matrix[i][i + 1] = h[i]
			rhs[i] = 6.0 * (secant[i] - secant[i - 1])
		}
	}
	values := solve_dense(matrix, rhs) or {
		return err
	}
	if boundary == .periodic {
		mut extended := values.clone()
		extended << values[0]
		return extended
	}
	return values
}

// CubicSpline.new fits a spline. Clamped boundaries require finite endpoint
// slopes; other boundary types ignore them.
pub fn CubicSpline.new(x []f64, y []f64, boundary SplineBoundary, left_slope f64, right_slope f64) !CubicSpline {
	check_knots(x, y) or {
		return err
	}
	if boundary == .periodic && x.len < 3 {
		return error('interpolate: periodic spline requires at least three samples')
	}
	if boundary == .clamped && (math.is_nan(left_slope) || math.is_inf(left_slope, 0)
		|| math.is_nan(right_slope) || math.is_inf(right_slope, 0)) {
		return error('interpolate: clamped slopes must be finite')
	}
	second := cubic_spline_second(x, y, boundary, left_slope, right_slope) or {
		return err
	}
	mut model := CubicSpline{
		x:        x.clone()
		y:        y.clone()
		boundary: boundary
	}
	model.second = second
	model.cumulative = []f64{len: x.len}
	for i in 0 .. x.len - 1 {
		model.cumulative[i + 1] = model.cumulative[i] + cubic_interval_integral(model, i, 1.0)
	}
	return model
}

fn cubic_interval_integral(model &CubicSpline, index int, t f64) f64 {
	h := model.x[index + 1] - model.x[index]
	slope := (model.y[index + 1] - model.y[index]) / h
	return h * (model.y[index] * t + 0.5 * h * slope * t * t +
		h * h / 6.0 * ((-t * t + t * t * t - t * t * t * t / 4.0) * model.second[index] +
			(t * t * t * t / 4.0 - t * t / 2.0) * model.second[index + 1]))
}

pub fn (model &CubicSpline) eval(x f64) !f64 {
	value := spline_interval_value(model, x, 0)
	if math.is_nan(value) {
		return error('interpolate: evaluation point is outside the sample range')
	}
	return value
}

pub fn (model &CubicSpline) derivative(x f64) !f64 {
	value := spline_interval_value(model, x, 1)
	if math.is_nan(value) {
		return error('interpolate: evaluation point is outside the sample range')
	}
	return value
}

pub fn (model &CubicSpline) integral(a f64, b f64) !f64 {
	if b < a {
		return -(model.integral(b, a) or { return err })
	}
	left_index := find_interval(model.x, a) or {
		return error('interpolate: integration bounds are outside the sample range')
	}
	right_index := find_interval(model.x, b) or {
		return error('interpolate: integration bounds are outside the sample range')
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
	slopes     []f64
	cumulative []f64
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
	mut model := PchipInterpolator{ x: x.clone(), y: y.clone() }
	model.slopes = slopes
	model.cumulative = []f64{len: n}
	for i in 0 .. n - 1 {
		model.cumulative[i + 1] = model.cumulative[i] +
			pchip_interval_integral(model, i, 1.0)
	}
	return model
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

pub fn (model &PchipInterpolator) integral(a f64, b f64) !f64 {
	if b < a {
		return -(model.integral(b, a) or { return err })
	}
	left_index := find_interval(model.x, a) or {
		return error('interpolate: integration bounds are outside the sample range')
	}
	right_index := find_interval(model.x, b) or {
		return error('interpolate: integration bounds are outside the sample range')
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
