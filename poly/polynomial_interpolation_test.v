module poly

import math

fn test_polynomial_interpolation_reproduces_knots() {
	x := [0.0, 1.0, 2.5, 4.0]
	y := [1.0, -2.0, 3.5, 0.25]
	model := PolynomialInterpolator.new(x, y)!
	for i in 0 .. x.len {
		assert model.eval(x[i])! == y[i]
	}
}

fn test_polynomial_interpolation_is_exact_for_quadratics() {
	x := [0.0, 0.5, 2.0, 3.0]
	y := x.map(it * it - 2.0 * it + 1.0)
	model := PolynomialInterpolator.new(x, y)!
	for query in [0.25, 1.0, 1.5, 2.75] {
		expected := query * query - 2.0 * query + 1.0
		assert math.abs(model.eval(query)! - expected) < 1e-12
		expected_derivative := 2.0 * query - 2.0
		assert math.abs(model.derivative(query)! - expected_derivative) < 1e-12
	}
}

fn test_polynomial_interpolation_cubic_value_and_derivative() {
	x := [-1.0, 0.0, 1.0, 2.0, 3.0]
	y := x.map(it * it * it - 2.0 * it)
	model := PolynomialInterpolator.new(x, y)!
	for query in [-0.5, 0.5, 1.5, 2.5] {
		expected := query * query * query - 2.0 * query
		assert math.abs(model.eval(query)! - expected) < 1e-11
		assert math.abs(model.derivative(query)! - (3.0 * query * query - 2.0)) < 1e-11
	}
	// Knot derivatives use the closed-form node limit.
	for i in 0 .. x.len {
		assert math.abs(model.derivative(x[i])! - (3.0 * x[i] * x[i] - 2.0)) < 1e-11
	}
}

fn test_polynomial_interpolation_integral_matches_analytic() {
	x := [0.0, 1.0, 2.0, 3.0]
	y := x.map(it * it)
	model := PolynomialInterpolator.new(x, y)!
	// x^2 over [0, 2] integrates to 8/3.
	assert math.abs(model.integral(0.0, 2.0)! - 8.0 / 3.0) < 1e-12
	assert math.abs(model.integral(2.0, 0.0)! + 8.0 / 3.0) < 1e-12
	assert math.abs(model.integral(1.5, 2.5)! - (math.pow(2.5, 3.0) - math.pow(1.5,
		3.0)) / 3.0) < 1e-12
}

fn test_polynomial_interpolation_weights_stay_finite_for_many_knots() {
	mut x := []f64{len: 100}
	mut y := []f64{len: 100}
	for i in 0 .. 100 {
		x[i] = f64(i) * 0.1
		y[i] = math.sin(x[i])
	}
	model := PolynomialInterpolator.new(x, y)!
	for weight in model.weights {
		assert !math.is_nan(weight) && !math.is_inf(weight, 0)
	}
	assert math.abs(model.eval(5.0)! - math.sin(5.0)) < 1e-6
}

fn test_polynomial_interpolation_rejects_extrapolation() {
	model := PolynomialInterpolator.new([0.0, 1.0, 2.0], [1.0, 2.0, 3.0])!
	model.eval(-0.5) or {
		assert err.msg().contains('knot range')
		return
	}
	assert false, 'extrapolation should be rejected'
}

fn test_polynomial_interpolation_rejects_nan_query() {
	model := PolynomialInterpolator.new([0.0, 1.0, 2.0], [1.0, 2.0, 3.0])!
	model.eval(math.nan()) or {
		assert err.msg().contains('NaN')
		return
	}
	assert false, 'NaN query should be rejected'
}

fn test_polynomial_interpolation_rejects_mismatched_knots() {
	if _ := PolynomialInterpolator.new([0.0, 1.0], [1.0]) {
		assert false, 'mismatched knot and value counts should be rejected'
	}
}

fn test_polynomial_interpolation_rejects_duplicate_knots() {
	if _ := PolynomialInterpolator.new([0.0, 1.0, 1.0], [1.0, 2.0, 3.0]) {
		assert false, 'duplicate knots should be rejected'
	}
}
