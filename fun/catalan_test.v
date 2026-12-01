module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_catalan_reference_values() {
	assert_close(catalan(0), 1.0, 1e-15)
	assert_close(catalan(1), 1.0, 1e-15)
	assert_close(catalan(2), 2.0, 1e-15)
	assert_close(catalan(3), 5.0, 1e-15)
	assert_close(catalan(4), 14.0, 1e-15)
	assert_close(catalan(5), 42.0, 1e-15)
	assert_close(catalan(10), 16796.0, 1e-10)
}

fn test_catalan_domains() {
	assert math.is_nan(catalan(-1))
	assert math.is_nan(catalan(26))
}
