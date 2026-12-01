module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_gudermannian_reference_values() {
	assert_close(gudermannian(0.0), 0.0, 1e-15)
	assert_close(gudermannian_inv(0.0), 0.0, 1e-15)
	assert_close(gudermannian(math.inf(1)), math.pi / 2.0, 1e-15)
	assert_close(gudermannian(math.inf(-1)), -math.pi / 2.0, 1e-15)
}

fn test_gudermannian_round_trip() {
	for x in [-3.0, -1.0, 0.5, 2.0] {
		assert_close(gudermannian_inv(gudermannian(x)), x, 1e-14)
	}
	for y in [-1.2, -0.5, 0.5, 1.2] {
		assert_close(gudermannian(gudermannian_inv(y)), y, 1e-14)
	}
}

fn test_gudermannian_domains() {
	assert math.is_nan(gudermannian(math.nan()))
	assert math.is_nan(gudermannian_inv(math.pi / 2.0))
	assert math.is_nan(gudermannian_inv(2.0))
	assert math.is_nan(gudermannian_inv(math.nan()))
}
