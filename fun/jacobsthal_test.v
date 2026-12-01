module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_jacobsthal_reference_values() {
	assert_close(jacobsthal(0), 0.0, 1e-15)
	assert_close(jacobsthal(1), 1.0, 1e-15)
	assert_close(jacobsthal(2), 1.0, 1e-15)
	assert_close(jacobsthal(3), 3.0, 1e-15)
	assert_close(jacobsthal(4), 5.0, 1e-15)
	assert_close(jacobsthal(5), 11.0, 1e-15)
	assert_close(jacobsthal(10), 341.0, 1e-15)
}

fn test_jacobsthal_domains() {
	assert math.is_nan(jacobsthal(-1))
}
