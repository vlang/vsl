module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_subfactorial_reference_values() {
	assert_close(subfactorial(0), 1.0, 1e-15)
	assert_close(subfactorial(1), 0.0, 1e-15)
	assert_close(subfactorial(2), 1.0, 1e-15)
	assert_close(subfactorial(3), 2.0, 1e-15)
	assert_close(subfactorial(4), 9.0, 1e-15)
	assert_close(subfactorial(5), 44.0, 1e-15)
	assert_close(subfactorial(6), 265.0, 1e-15)
}

fn test_subfactorial_domains() {
	assert math.is_nan(subfactorial(-1))
	assert math.is_nan(subfactorial(200))
}
