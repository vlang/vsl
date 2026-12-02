module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_jacobsthal_lucas_reference_values() {
	assert_close(jacobsthal_lucas(0), 2.0, 1e-15)
	assert_close(jacobsthal_lucas(1), 1.0, 1e-15)
	assert_close(jacobsthal_lucas(2), 5.0, 1e-15)
	assert_close(jacobsthal_lucas(3), 7.0, 1e-15)
	assert_close(jacobsthal_lucas(4), 17.0, 1e-15)
	assert_close(jacobsthal_lucas(5), 31.0, 1e-15)
	assert_close(jacobsthal_lucas(10), 1025.0, 1e-15)
}

fn test_jacobsthal_lucas_domains() {
	assert math.is_nan(jacobsthal_lucas(-1))
}
