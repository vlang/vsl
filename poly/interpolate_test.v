module poly

import math

fn test_linear_interpolator_reference() {
	x := [f64(0.0), 1.0, 2.0, 3.0]
	y := [f64(0.0), 1.0, 4.0, 9.0]
	mut model := LinearInterpolator.new(x, y) or {
		assert false, 'linear construction failed'
		return
	}
	value := model.eval(f64(0.5)) or {
		assert false, 'linear eval failed'
		return
	}
	assert math.abs(value - 0.5) < 1e-12
	assert math.abs(model.eval(2.0)! - 4.0) < 1e-12
	assert math.abs(model.derivative(1.5)! - 3.0) < 1e-12
	assert math.abs(model.integral(0.0, 3.0)! - 9.5) < 1e-12

	iface := Interpolator(&model)
	assert math.abs(iface.eval(0.5)! - 0.5) < 1e-12
	assert math.abs(iface.integral(0.0, 3.0)! - 9.5) < 1e-12
}

fn test_clamped_spline_reproduces_quadratic() {
	x := [f64(0.0), 1.0, 2.0, 3.0]
	y := [f64(0.0), 1.0, 4.0, 9.0]
	mut model := CubicSpline.new(x, y, .clamped, 0.0, 6.0) or {
		assert false, 'clamped fit failed'
		return
	}
	for second in model.second {
		assert math.abs(second - 2.0) < 1e-10
	}
	assert math.abs(model.eval(0.5)! - 0.25) < 1e-10
	assert math.abs(model.eval(2.5)! - 6.25) < 1e-10
	assert math.abs(model.derivative(0.5)! - 1.0) < 1e-10
	assert math.abs(model.integral(0.0, 3.0)! - 9.0) < 1e-10
}

fn test_natural_spline_reference() {
	x := [f64(0.0), 1.0, 2.0, 3.0]
	y := [f64(0.0), 1.0, 4.0, 9.0]
	mut model := CubicSpline.new(x, y, .natural, 0.0, 0.0) or {
		assert false, 'natural fit failed'
		return
	}
	assert math.abs(model.second[0]) < 1e-12
	assert math.abs(model.second[3]) < 1e-12
	assert math.abs(model.second[1] - 2.4) < 1e-10
	assert math.abs(model.eval(0.5)! - 0.35) < 1e-10
	assert math.abs(model.derivative(0.5)! - 0.9) < 1e-10
	assert math.abs(model.integral(0.0, 3.0)! - 9.1) < 1e-10
}

fn test_periodic_spline_is_continuous_at_boundary() {
	x := [f64(0.0), 1.0, 2.0, 3.0]
	y := [f64(0.0), 1.0, 0.5, 0.0]
	mut model := CubicSpline.new(x, y, .periodic, 0.0, 0.0) or {
		assert false, 'periodic fit failed: ${err}'
		return
	}
	assert math.abs(model.eval(0.0)! - model.eval(3.0)!) < 1e-10
	assert math.abs(model.derivative(0.0)! - model.derivative(3.0)!) < 1e-10
	assert !math.is_nan(model.integral(0.0, 3.0)!)
}

fn test_pchip_is_shape_preserving() {
	x := [f64(0.0), 1.0, 2.0, 3.0]
	y := [f64(0.0), 1.0, 4.0, 9.0]
	mut model := PchipInterpolator.new(x, y) or {
		assert false, 'pchip fit failed'
		return
	}
	for knot in x {
		assert math.abs(model.eval(knot)! - (knot * knot)) < 1e-10
	}
	for probe in [f64(0.25), 0.5, 1.5, 2.5] {
		assert math.abs(model.eval(probe)! - probe * probe) < 0.3
		assert model.derivative(probe)! >= 0.0
	}
	integral := model.integral(0.0, 3.0)!
	assert math.abs(integral - 9.0) < 0.1

	iface := Interpolator(&model)
	assert math.abs(iface.eval(1.5)! - model.eval(1.5)!) < 1e-12
}

fn test_pchip_does_not_overshoot_flat_region() {
	x := [f64(0.0), 1.0, 2.0, 3.0]
	y := [f64(0.0), 1.0, 1.0, 0.0]
	mut model := PchipInterpolator.new(x, y) or {
		assert false, 'pchip fit failed'
		return
	}
	for probe in [f64(1.1), 1.5, 1.9] {
		value := model.eval(probe)!
		assert value >= 0.0 && value <= 1.0
	}
}

fn test_integral_reverses_bounds() {
	mut model := LinearInterpolator.new([f64(0.0), 1.0], [f64(0.0), 2.0]) or {
		assert false, 'linear construction failed'
		return
	}
	forward := model.integral(0.0, 1.0)!
	backward := model.integral(1.0, 0.0)!
	assert math.abs(forward - 1.0) < 1e-12
	assert math.abs(forward + backward) < 1e-12
}

fn test_linear_rejects_decreasing_knots() {
	LinearInterpolator.new([f64(2.0), 1.0], [f64(1.0), 2.0]) or {
		return
	}
	assert false, 'expected decreasing knots to be rejected'
}

fn test_linear_rejects_mismatched_lengths() {
	LinearInterpolator.new([f64(0.0), 1.0], [f64(1.0)]) or {
		return
	}
	assert false, 'expected mismatched lengths to be rejected'
}

fn test_linear_rejects_extrapolation() {
	mut model := LinearInterpolator.new([f64(0.0), 1.0], [f64(0.0), 1.0]) or {
		assert false, 'linear construction failed'
		return
	}
	model.eval(2.0) or {
		return
	}
	assert false, 'expected extrapolation to be rejected'
}

fn test_periodic_spline_rejects_mismatched_endpoints() {
	CubicSpline.new([f64(0.0), 1.0, 2.0, 3.0], [0.0, 1.0, 2.0, 5.0], .periodic, 0.0, 0.0) or {
		return
	}
	assert false, 'expected a non-periodic endpoint to be rejected'
}

fn test_spline_rejects_non_finite_clamped_slope() {
	CubicSpline.new([f64(0.0), 1.0], [f64(0.0), 1.0], .clamped, math.nan(), 0.0) or {
		return
	}
	assert false, 'expected a non-finite clamped slope to be rejected'
}

fn test_natural_spline_handles_tiny_knot_spacing() {
	x := [f64(0.0), 1e-281, 2e-281]
	y := [f64(0.0), 1e-281, 2e-281]
	mut model := CubicSpline.new(x, y, .natural, 0.0, 0.0) or {
		assert false, 'natural fit failed: ${err}'
		return
	}
	assert math.abs(model.eval(1e-281)! / 1e-281 - 1.0) < 1e-9
}

fn test_linear_integral_avoids_prefix_cancellation() {
	mut model := LinearInterpolator.new([f64(0.0), 1.0, 2.0], [1e20, 1.0, 1.0]) or {
		assert false, 'linear construction failed'
		return
	}
	assert math.abs(model.integral(1.0, 2.0)! - 1.0) < 1e-12
}

fn test_cubic_integral_avoids_prefix_cancellation() {
	mut model := CubicSpline.new([f64(0.0), 1.0, 2.0], [1e20, 1.0, 1.0], .clamped, -3e20, 0.0) or {
		assert false, 'clamped fit failed: ${err}'
		return
	}
	assert math.abs(model.integral(1.0, 2.0)! - 1.0) < 1e-9
}

fn test_pchip_integral_avoids_prefix_cancellation() {
	mut model := PchipInterpolator.new([f64(0.0), 1.0, 2.0], [1e20, 1.0, 1.0]) or {
		assert false, 'pchip construction failed'
		return
	}
	assert math.abs(model.integral(1.0, 2.0)! - 1.0) < 1e-12
}

fn test_pchip_preserves_tiny_affine_slopes() {
	x := [f64(0.0), 1.0, 2.0]
	y := [f64(0.0), 1e-200, 2e-200]
	mut model := PchipInterpolator.new(x, y) or {
		assert false, 'pchip fit failed: ${err}'
		return
	}
	assert math.abs(model.derivative(1.0)! / 1e-200 - 1.0) < 1e-9
	assert math.abs(model.eval(0.25)! / 1e-200 - 0.25) < 1e-9
}

fn test_thomas_solver_rejects_singular_system() {
	thomas_solve(
		[f64(0.0), 1.0],
		[f64(1.0), 1.0],
		[f64(1.0), 0.0],
		[f64(1.0), 1.0],
	) or {
		return
	}
	assert false, 'expected a singular system to be rejected'
}

fn test_nan_queries_are_rejected() {
	mut linear := LinearInterpolator.new([f64(0.0), 1.0], [f64(0.0), 1.0]) or {
		assert false, 'linear construction failed'
		return
	}
	mut spline := CubicSpline.new([f64(0.0), 1.0, 2.0], [f64(0.0), 1.0, 4.0], .natural, 0.0, 0.0) or {
		assert false, 'spline construction failed'
		return
	}
	mut pchip := PchipInterpolator.new([f64(0.0), 1.0], [f64(0.0), 1.0]) or {
		assert false, 'pchip construction failed'
		return
	}
	for curve in [Interpolator(&linear), Interpolator(&spline), Interpolator(&pchip)] {
		if _ := curve.eval(math.nan()) {
			assert false, 'expected a NaN evaluation point to be rejected'
		}
		if _ := curve.derivative(math.nan()) {
			assert false, 'expected a NaN derivative point to be rejected'
		}
		if _ := curve.integral(math.nan(), 0.5) {
			assert false, 'expected a NaN integration bound to be rejected'
		}
	}
}

fn test_spline_handles_large_knot_table() {
	n := 2000
	mut x := []f64{len: n}
	mut y := []f64{len: n}
	for i in 0 .. n {
		x[i] = f64(i)
		y[i] = f64(i) * 0.5
	}
	mut model := CubicSpline.new(x, y, .natural, 0.0, 0.0) or {
		assert false, 'large spline fit failed: ${err}'
		return
	}
	assert math.abs(model.eval(1000.5)! - 500.25) < 1e-10
	assert math.abs(model.derivative(1000.5)! - 0.5) < 1e-10
	assert math.abs(model.integral(0.0, 1999.0)! - 0.25 * 1999.0 * 1999.0) < 1e-6
}

fn assert_integral_reverses_bounds(curve Interpolator) {
	forward := curve.integral(0.5, 1.5) or {
		assert false, 'integration failed'
		return
	}
	backward := curve.integral(1.5, 0.5) or {
		assert false, 'integration failed'
		return
	}
	assert forward > 0.0
	assert math.abs(forward + backward) < 1e-12
}

fn assert_integral_rejects_out_of_range(curve Interpolator) {
	// Do not return from the first rejection: both bounds must be checked.
	mut lower_rejected := false
	curve.integral(-1.0, 1.0) or {
		lower_rejected = true
	}
	assert lower_rejected, 'expected an out-of-range lower bound to be rejected'
	mut upper_rejected := false
	curve.integral(0.0, 5.0) or {
		upper_rejected = true
	}
	assert upper_rejected, 'expected an out-of-range upper bound to be rejected'
}

fn test_integral_contract_preserved_for_all_methods() {
	x := [f64(0.0), 1.0, 2.0]
	y := [f64(0.0), 1.0, 4.0]
	mut linear := LinearInterpolator.new(x, y) or {
		assert false, 'linear construction failed'
		return
	}
	mut spline := CubicSpline.new(x, y, .natural, 0.0, 0.0) or {
		assert false, 'spline construction failed'
		return
	}
	mut pchip := PchipInterpolator.new(x, y) or {
		assert false, 'pchip construction failed'
		return
	}
	for curve in [Interpolator(&linear), Interpolator(&spline), Interpolator(&pchip)] {
		assert_integral_reverses_bounds(curve)
		assert_integral_rejects_out_of_range(curve)
	}
}
