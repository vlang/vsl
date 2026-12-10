module deriv

import math

fn gradient_test_function(x []f64) f64 {
	return x[0] * x[0] * x[1] + math.sin(x[1])
}

fn gradient_test_huge_offset(x []f64) f64 {
	return 1.5e308 + x[0] * x[0]
}

fn gradient_test_non_finite(_ []f64) f64 {
	return math.inf(1)
}

fn test_gradient_matches_analytic_values() {
	x := [2.0, 0.5]
	result := gradient(gradient_test_function, x, 1e-3)!
	assert result.values.len == 2
	assert result.evaluations == 16
	assert math.abs(result.values[0] - 2.0 * x[0] * x[1]) < 1e-8
	assert math.abs(result.values[1] - (x[0] * x[0] + math.cos(x[1]))) < 1e-8
	for estimate in result.error_estimate {
		assert estimate >= 0.0
	}
	assert x == [2.0, 0.5]
}

fn test_gradient_avoids_scaled_difference_overflow() {
	result := gradient(gradient_test_huge_offset, [1e153], 1e-3)!
	assert math.abs(result.values[0] - 2e153) < 1e145
}

fn test_gradient_rejects_empty_input() {
	if _ := gradient(gradient_test_function, []f64{}, 1e-3) {
		assert false, 'expected an error for empty input'
	}
}

fn test_gradient_rejects_non_positive_step() {
	if _ := gradient(gradient_test_function, [1.0, 2.0], -1e-3) {
		assert false, 'expected an error for a negative step'
	}
}

fn test_gradient_rejects_unrepresentable_step() {
	if _ := gradient(gradient_test_function, [1e300, 1.0], 1e-3) {
		assert false, 'expected an error for a step that does not change x'
	}
}

fn test_gradient_rejects_non_finite_function_value() {
	if _ := gradient(gradient_test_non_finite, [1.0], 1e-3) {
		assert false, 'expected an error for a non-finite function value'
	}
}

fn test_gradient_rejects_non_finite_coordinate() {
	if _ := gradient(gradient_test_function, [math.nan(), 1.0], 1e-3) {
		assert false, 'expected an error for a non-finite coordinate'
	}
}
