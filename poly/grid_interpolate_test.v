module poly

import math

fn make_grid_fixture() ([]f64, []f64, [][]f64) {
	x := [f64(0.0), 0.5, 2.0, 3.5, 5.0]
	y := [f64(-1.0), 0.0, 1.5, 4.0]
	mut values := [][]f64{len: x.len, init: []f64{len: y.len}}
	for i, xi in x {
		for j, yj in y {
			values[i][j] = math.sin(0.6 * xi) + 0.3 * yj * yj - 0.2 * xi * yj
		}
	}
	return x, y, values
}

fn test_regular_grid_2d_bilinear_and_bicubic_match_numpy_nonuniform() {
	x, y, values := make_grid_fixture()
	bilinear := RegularGridInterpolator2D.new(x, y, values, method: .bilinear)!
	bicubic := RegularGridInterpolator2D.new(x, y, values, method: .bicubic)!

	queries := [
		[0.25, -0.5],
		[1.2, 0.75],
		[2.75, 2.5],
		[4.8, 3.9],
		[0.0, -1.0],
		[5.0, 4.0],
	]
	expected_bilinear := [
		0.322760103330670,
		0.750062350337420,
		1.847624226308050,
		1.128398589205068,
		0.300000000000000,
		0.941120008059867,
	]
	expected_bicubic := [
		0.282869836242406,
		0.612487073499405,
		1.636289212326260,
		1.113205050722630,
		0.300000000000000,
		0.941120008059867,
	]
	expected_grad_x := [
		0.693482529611176,
		0.300744009354730,
		-0.546338194332271,
		-1.343506690417703,
		0.800808878476665,
		-1.368132819132728,
	]
	expected_grad_y := [
		-0.377814569536424,
		0.203294701986755,
		1.074172185430464,
		1.011298013245033,
		-0.411258278145695,
		0.972847682119205,
	]

	got_bilinear := bilinear.eval_many(queries)!
	got_bicubic := bicubic.eval_many(queries)!
	for idx, q in queries {
		assert math.abs(got_bilinear[idx] - expected_bilinear[idx]) < 1e-12
		assert math.abs(got_bicubic[idx] - expected_bicubic[idx]) < 1e-12
		gx, gy := bicubic.gradient(q[0], q[1])!
		assert math.abs(gx - expected_grad_x[idx]) < 1e-12
		assert math.abs(gy - expected_grad_y[idx]) < 1e-12
	}
}

fn test_regular_grid_2d_exact_at_knots_and_bilinear_reproduction() {
	x := [f64(-1.0), 0.5, 3.0]
	y := [f64(2.0), 4.0, 7.5]
	mut values := [][]f64{len: x.len, init: []f64{len: y.len}}
	for i, xi in x {
		for j, yj in y {
			values[i][j] = 1.5 - 2.0 * xi + 3.0 * yj + 0.5 * xi * yj
		}
	}
	bilinear := RegularGridInterpolator2D.new(x, y, values, method: .bilinear)!
	bicubic := RegularGridInterpolator2D.new(x, y, values, method: .bicubic)!

	for i, xi in x {
		for j, yj in y {
			assert math.abs(bilinear.eval(xi, yj)! - values[i][j]) < 1e-12
			assert math.abs(bicubic.eval(xi, yj)! - values[i][j]) < 1e-12
		}
	}
	for probe in [[f64(-0.2), 3.1], [1.7, 5.8], [2.9, 7.4]] {
		exact := 1.5 - 2.0 * probe[0] + 3.0 * probe[1] + 0.5 * probe[0] * probe[1]
		assert math.abs(bilinear.eval(probe[0], probe[1])! - exact) < 1e-12
		assert math.abs(bicubic.eval(probe[0], probe[1])! - exact) < 1e-12
	}
}

fn test_regular_grid_2d_bicubic_matches_1d_natural_spline_slices() {
	x, y, values := make_grid_fixture()
	bicubic := RegularGridInterpolator2D.new(x, y, values, method: .bicubic)!
	// Along fixed y[1], bicubic matches 1D CubicSpline(.natural) along x.
	mut col := []f64{len: x.len}
	for i in 0 .. x.len {
		col[i] = values[i][1]
	}
	spline_x := CubicSpline.new(x, col, .natural, 0.0, 0.0)!
	for qx in [f64(0.1), 1.3, 2.8, 4.4] {
		assert math.abs(bicubic.eval(qx, y[1])! - spline_x.eval(qx)!) < 1e-12
		gx, _ := bicubic.gradient(qx, y[1])!
		assert math.abs(gx - spline_x.derivative(qx)!) < 1e-12
	}
}

fn test_regular_grid_2d_bicubic_c1_continuity_across_grid_lines() {
	x, y, values := make_grid_fixture()
	bicubic := RegularGridInterpolator2D.new(x, y, values, method: .bicubic)!
	eps := 1e-7
	// Cross interior x = 2.0 and y = 1.5 boundaries.
	v_left := bicubic.eval(2.0 - eps, 1.5 - eps)!
	v_right := bicubic.eval(2.0 + eps, 1.5 + eps)!
	assert math.abs(v_left - v_right) < 1e-5

	gxl, gyl := bicubic.gradient(2.0 - eps, 0.7)!
	gxr, gyr := bicubic.gradient(2.0 + eps, 0.7)!
	assert math.abs(gxl - gxr) < 1e-5
	assert math.abs(gyl - gyr) < 1e-5
}

fn test_regular_grid_2d_clamp_mode_clamps_to_boundary() {
	x, y, values := make_grid_fixture()
	clamped := RegularGridInterpolator2D.new(x, y, values,
		method:      .bicubic
		bounds_mode: .clamp
	)!
	assert math.abs(clamped.eval(-5.0, -10.0)! - values[0][0]) < 1e-12
	assert math.abs(clamped.eval(10.0, 20.0)! - values[x.len - 1][y.len - 1]) < 1e-12
	assert math.abs(clamped.eval(-1.0, 1.5)! - clamped.eval(x[0], 1.5)!) < 1e-12
}

fn test_regular_grid_2d_rejects_out_of_bounds_in_strict_mode() {
	x, y, values := make_grid_fixture()
	strict := RegularGridInterpolator2D.new(x, y, values,
		method:      .bilinear
		bounds_mode: .error_out_of_bounds
	)!
	if _ := strict.eval(-0.1, 0.0) {
		assert false, 'expected out-of-bounds x to fail'
	}
}

fn test_regular_grid_2d_rejects_out_of_bounds_y_in_strict_mode() {
	x, y, values := make_grid_fixture()
	strict := RegularGridInterpolator2D.new(x, y, values)!
	if _ := strict.eval(1.0, 4.1) {
		assert false, 'expected out-of-bounds y to fail'
	}
}

fn test_regular_grid_2d_clamp_mode_still_rejects_nan_query() {
	x, y, values := make_grid_fixture()
	clamped := RegularGridInterpolator2D.new(x, y, values, bounds_mode: .clamp)!
	if _ := clamped.eval(math.nan(), 0.0) {
		assert false, 'expected NaN query to fail even in clamp mode'
	}
}

fn test_regular_grid_2d_rejects_non_monotonic_x() {
	if _ := RegularGridInterpolator2D.new([0.0, 1.0, 1.0], [0.0, 1.0], [[1.0, 2.0], [3.0, 4.0],
		[5.0, 6.0]])
	{
		assert false, 'expected non-strictly-increasing x axis to fail'
	}
}

fn test_regular_grid_2d_rejects_decreasing_y() {
	if _ := RegularGridInterpolator2D.new([0.0, 1.0], [1.0, 0.0], [[1.0, 2.0], [3.0, 4.0]]) {
		assert false, 'expected decreasing y axis to fail'
	}
}

fn test_regular_grid_2d_rejects_shape_mismatch() {
	if _ := RegularGridInterpolator2D.new([0.0, 1.0], [0.0, 1.0], [[1.0, 2.0]]) {
		assert false, 'expected values row mismatch to fail'
	}
}

fn test_regular_grid_2d_rejects_non_finite_value() {
	if _ := RegularGridInterpolator2D.new([0.0, 1.0], [0.0, 1.0], [[1.0, math.inf(1)], [3.0, 4.0]])
	{
		assert false, 'expected non-finite grid value to fail'
	}
}

fn test_regular_grid_2d_eval_many_rejects_wrong_point_width() {
	x, y, values := make_grid_fixture()
	interp := RegularGridInterpolator2D.new(x, y, values)!
	if _ := interp.eval_many([[1.0, 1.0, 2.0]]) {
		assert false, 'expected query point with wrong length to fail'
	}
}
