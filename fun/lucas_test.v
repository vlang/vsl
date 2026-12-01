module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_lucas_reference_values() {
	assert_close(lucas(0), 2.0, 1e-15)
	assert_close(lucas(1), 1.0, 1e-15)
	assert_close(lucas(2), 3.0, 1e-15)
	assert_close(lucas(3), 4.0, 1e-15)
	assert_close(lucas(4), 7.0, 1e-15)
	assert_close(lucas(5), 11.0, 1e-15)
	assert_close(lucas(10), 123.0, 1e-15)
}

fn test_lucas_domains() {
	assert math.is_nan(lucas(-1))
}
