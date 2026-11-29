module interpolate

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

fn test_interpolation_rejects_invalid_inputs() {
	LinearInterpolator.new([f64(2.0), 1.0], [f64(1.0), 2.0]) or {
		return
	}
	assert false, 'expected decreasing knots to be rejected'
	LinearInterpolator.new([f64(0.0), 1.0], [f64(1.0)]) or {
		return
	}
	assert false, 'expected mismatched lengths to be rejected'
	mut model := LinearInterpolator.new([f64(0.0), 1.0], [f64(0.0), 1.0]) or {
		assert false, 'linear construction failed'
		return
	}
	model.eval(2.0) or {
		return
	}
	assert false, 'expected extrapolation to be rejected'
	CubicSpline.new([f64(0.0), 1.0, 2.0, 3.0], [0.0, 1.0, 2.0, 5.0], .periodic, 0.0, 0.0) or {
		return
	}
	assert false, 'expected a non-periodic endpoint to be rejected'
	CubicSpline.new([f64(0.0), 1.0], [f64(0.0), 1.0], .clamped, math.nan(), 0.0) or {
		return
	}
	assert false, 'expected a non-finite clamped slope to be rejected'
}
