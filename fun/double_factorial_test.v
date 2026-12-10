module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_double_factorial_reference_values() {
	assert_close(double_factorial(-1), 1.0, 1e-15)
	assert_close(double_factorial(0), 1.0, 1e-15)
	assert_close(double_factorial(1), 1.0, 1e-15)
	assert_close(double_factorial(2), 2.0, 1e-15)
	assert_close(double_factorial(3), 3.0, 1e-15)
	assert_close(double_factorial(5), 15.0, 1e-15)
	assert_close(double_factorial(6), 48.0, 1e-15)
	assert_close(double_factorial(8), 384.0, 1e-15)
}

fn test_double_factorial_domains() {
	assert math.is_nan(double_factorial(-2))
	assert math.is_nan(double_factorial(200))
}
