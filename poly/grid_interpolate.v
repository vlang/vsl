module poly

import math

// GridInterpolationMethod2D selects the interpolation kernel used by
// RegularGridInterpolator2D.
pub enum GridInterpolationMethod2D {
	bilinear
	bicubic
}

// GridBoundsMode selects how out-of-range query coordinates are handled.
pub enum GridBoundsMode {
	error_out_of_bounds
	clamp
}

// RegularGridInterpolator2DConfig configures RegularGridInterpolator2D.
@[params]
pub struct RegularGridInterpolator2DConfig {
pub:
	method      GridInterpolationMethod2D = .bilinear
	bounds_mode GridBoundsMode            = .error_out_of_bounds
}

// RegularGridInterpolator2D interpolates tabulated values `values[i][j]` over
// strictly increasing finite 1D coordinate axes `x` and `y`.
// `.bilinear` uses piecewise bilinear interpolation on each grid cell;
// `.bicubic` uses a C2 tensor-product natural cubic spline precomputed at
// construction time for O(log nx + log ny) evaluation.
pub struct RegularGridInterpolator2D {
pub:
	x           []f64
	y           []f64
	values      [][]f64
	method      GridInterpolationMethod2D
	bounds_mode GridBoundsMode
mut:
	fx  [][]f64
	fy  [][]f64
	fxy [][]f64
}

fn validate_grid_axis(axis []f64, name string) ! {
	if axis.len < 2 {
		return error('poly.grid_interpolate: ${name} axis must have at least two knots')
	}
	for i, value in axis {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return error('poly.grid_interpolate: ${name} axis knots must be finite')
		}
		if i > 0 && value <= axis[i - 1] {
			return error('poly.grid_interpolate: ${name} axis must be strictly increasing')
		}
	}
}

fn natural_spline_knot_derivatives(axis []f64, y_vals []f64) ![]f64 {
	second := cubic_spline_second(axis, y_vals, .natural, 0.0, 0.0)!
	n := axis.len
	mut deriv := []f64{len: n}
	for i in 0 .. n - 1 {
		h := axis[i + 1] - axis[i]
		slope := (y_vals[i + 1] - y_vals[i]) / h
		deriv[i] = slope - (h / 6.0) * (2.0 * second[i] + second[i + 1])
	}
	h_last := axis[n - 1] - axis[n - 2]
	slope_last := (y_vals[n - 1] - y_vals[n - 2]) / h_last
	deriv[n - 1] = slope_last + (h_last / 6.0) * (second[n - 2] + 2.0 * second[n - 1])
	return deriv
}

fn compute_bicubic_partials(x []f64, y []f64, values [][]f64) !([][]f64, [][]f64, [][]f64) {
	nx := x.len
	ny := y.len
	mut fx := [][]f64{len: nx, init: []f64{len: ny}}
	mut fy := [][]f64{len: nx, init: []f64{len: ny}}
	mut fxy := [][]f64{len: nx, init: []f64{len: ny}}

	for i in 0 .. nx {
		row_deriv := natural_spline_knot_derivatives(y, values[i])!
		for j in 0 .. ny {
			fy[i][j] = row_deriv[j]
		}
	}
	for j in 0 .. ny {
		mut col_vals := []f64{len: nx}
		mut col_fy := []f64{len: nx}
		for i in 0 .. nx {
			col_vals[i] = values[i][j]
			col_fy[i] = fy[i][j]
		}
		col_fx := natural_spline_knot_derivatives(x, col_vals)!
		col_fxy := natural_spline_knot_derivatives(x, col_fy)!
		for i in 0 .. nx {
			fx[i][j] = col_fx[i]
			fxy[i][j] = col_fxy[i]
		}
	}
	return fx, fy, fxy
}

// RegularGridInterpolator2D.new validates the strictly increasing finite grid
// axes and rectangular finite value matrix, precomputing spline derivatives
// when `.bicubic` is selected.
pub fn RegularGridInterpolator2D.new(x []f64, y []f64, values [][]f64, config RegularGridInterpolator2DConfig) !RegularGridInterpolator2D {
	validate_grid_axis(x, 'x')!
	validate_grid_axis(y, 'y')!
	if values.len != x.len {
		return error('poly.grid_interpolate: values row count must match x length')
	}
	for i, row in values {
		if row.len != y.len {
			return error('poly.grid_interpolate: values row ${i} length must match y length')
		}
		for value in row {
			if math.is_nan(value) || math.is_inf(value, 0) {
				return error('poly.grid_interpolate: grid values must be finite')
			}
		}
	}
	mut fx := [][]f64{}
	mut fy := [][]f64{}
	mut fxy := [][]f64{}
	if config.method == .bicubic {
		fx, fy, fxy = compute_bicubic_partials(x, y, values)!
	}
	return RegularGridInterpolator2D{
		x:           x.clone()
		y:           y.clone()
		values:      values.map(it.clone())
		method:      config.method
		bounds_mode: config.bounds_mode
		fx:          fx
		fy:          fy
		fxy:         fxy
	}
}

fn (model &RegularGridInterpolator2D) resolve_coordinate(axis []f64, coord f64, name string) !(int, f64) {
	if math.is_nan(coord) || math.is_inf(coord, 0) {
		return error('poly.grid_interpolate: query ${name} coordinate must be finite')
	}
	mut q := coord
	if q < axis[0] || q > axis[axis.len - 1] {
		if model.bounds_mode == .error_out_of_bounds {
			return error('poly.grid_interpolate: query ${name} coordinate is outside the grid range')
		}
		if q < axis[0] {
			q = axis[0]
		} else {
			q = axis[axis.len - 1]
		}
	}
	idx := find_interval(axis, q)!
	return idx, q
}

fn (model &RegularGridInterpolator2D) evaluate_cell(qx f64, qy f64) !(f64, f64, f64) {
	i, cx := model.resolve_coordinate(model.x, qx, 'x')!
	j, cy := model.resolve_coordinate(model.y, qy, 'y')!
	dx := model.x[i + 1] - model.x[i]
	dy := model.y[j + 1] - model.y[j]
	u := (cx - model.x[i]) / dx
	v := (cy - model.y[j]) / dy

	f00 := model.values[i][j]
	f01 := model.values[i][j + 1]
	f10 := model.values[i + 1][j]
	f11 := model.values[i + 1][j + 1]

	if model.method == .bilinear {
		om_u := 1.0 - u
		om_v := 1.0 - v
		val := om_u * om_v * f00 + om_u * v * f01 + u * om_v * f10 + u * v * f11
		df_dx := (om_v * (f10 - f00) + v * (f11 - f01)) / dx
		df_dy := (om_u * (f01 - f00) + u * (f11 - f10)) / dy
		return val, df_dx, df_dy
	}

	u2 := u * u
	u3 := u2 * u
	v2 := v * v
	v3 := v2 * v

	hu := [
		2.0 * u3 - 3.0 * u2 + 1.0,
		-2.0 * u3 + 3.0 * u2,
		u3 - 2.0 * u2 + u,
		u3 - u2,
	]
	hv := [
		2.0 * v3 - 3.0 * v2 + 1.0,
		-2.0 * v3 + 3.0 * v2,
		v3 - 2.0 * v2 + v,
		v3 - v2,
	]
	dhu := [
		6.0 * u2 - 6.0 * u,
		-6.0 * u2 + 6.0 * u,
		3.0 * u2 - 4.0 * u + 1.0,
		3.0 * u2 - 2.0 * u,
	]
	dhv := [
		6.0 * v2 - 6.0 * v,
		-6.0 * v2 + 6.0 * v,
		3.0 * v2 - 4.0 * v + 1.0,
		3.0 * v2 - 2.0 * v,
	]

	c := [
		[f00, f01, dy * model.fy[i][j], dy * model.fy[i][j + 1]],
		[f10, f11, dy * model.fy[i + 1][j], dy * model.fy[i + 1][j + 1]],
		[dx * model.fx[i][j], dx * model.fx[i][j + 1], dx * dy * model.fxy[i][j],
			dx * dy * model.fxy[i][j + 1]],
		[dx * model.fx[i + 1][j], dx * model.fx[i + 1][j + 1], dx * dy * model.fxy[i + 1][j],
			dx * dy * model.fxy[i + 1][j + 1]],
	]

	mut val := 0.0
	mut du := 0.0
	mut dv := 0.0
	for p in 0 .. 4 {
		mut row_hv := 0.0
		mut row_dhv := 0.0
		for q in 0 .. 4 {
			row_hv += c[p][q] * hv[q]
			row_dhv += c[p][q] * dhv[q]
		}
		val += hu[p] * row_hv
		du += dhu[p] * row_hv
		dv += hu[p] * row_dhv
	}
	return val, du / dx, dv / dy
}

// eval returns the interpolated value at (x, y).
pub fn (model &RegularGridInterpolator2D) eval(x f64, y f64) !f64 {
	val, _, _ := model.evaluate_cell(x, y)!
	return val
}

// gradient returns the partial derivatives (df/dx, df/dy) at (x, y).
pub fn (model &RegularGridInterpolator2D) gradient(x f64, y f64) !(f64, f64) {
	_, gx, gy := model.evaluate_cell(x, y)!
	return gx, gy
}

// eval_many evaluates the interpolator at a list of `[x, y]` query points.
pub fn (model &RegularGridInterpolator2D) eval_many(points [][]f64) ![]f64 {
	mut results := []f64{len: points.len}
	for index, point in points {
		if point.len != 2 {
			return error('poly.grid_interpolate: query point ${index} must have length 2')
		}
		results[index] = model.eval(point[0], point[1])!
	}
	return results
}
