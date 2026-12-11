module deriv

import math
import vsl.func

fn sd_cubic(x f64, _ []f64) f64 {
	return x * x * x
}

fn sd_exp(x f64, _ []f64) f64 {
	return math.exp(x)
}

fn sd_sin(x f64, _ []f64) f64 {
	return math.sin(x)
}

fn sd_non_finite(_ f64, _ []f64) f64 {
	return math.nan()
}

fn test_second_derivative_matches_analytic_functions() {
	for x in [0.0, 0.5, 2.0, -1.5] {
		cubic, cubic_error := second_derivative(func.Fn.new(f: sd_cubic), x, 1e-3)!
		assert math.abs(cubic - 6.0 * x) < 1e-6
		assert cubic_error >= 0.0
		exponential, exponential_error := second_derivative(func.Fn.new(f: sd_exp), x,
			1e-3)!
		assert math.abs(exponential - math.exp(x)) < 1e-6
		assert exponential_error >= 0.0
		sine, sine_error := second_derivative(func.Fn.new(f: sd_sin), x, 1e-3)!
		assert math.abs(sine + math.sin(x)) < 1e-6
		assert sine_error >= 0.0
	}
}

fn test_second_derivative_rejects_non_positive_step() {
	if _, _ := second_derivative(func.Fn.new(f: sd_cubic), 1.0, 0.0) {
		assert false, 'expected an error for a zero step'
	}
}

fn test_second_derivative_rejects_non_finite_step() {
	if _, _ := second_derivative(func.Fn.new(f: sd_cubic), 1.0, math.nan()) {
		assert false, 'expected an error for a NaN step'
	}
}

fn test_second_derivative_rejects_unrepresentable_step() {
	if _, _ := second_derivative(func.Fn.new(f: sd_cubic), 1e300, 1e-3) {
		assert false, 'expected an error for a step that does not change x'
	}
}

fn test_second_derivative_rejects_non_finite_function_value() {
	if _, _ := second_derivative(func.Fn.new(f: sd_non_finite), 1.0, 1e-3) {
		assert false, 'expected an error for a non-finite function value'
	}
}
