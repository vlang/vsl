module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_stirling2_reference_values() {
	assert_close(stirling2(0, 0), 1.0, 1e-15)
	assert_close(stirling2(3, 2), 3.0, 1e-15)
	assert_close(stirling2(4, 2), 7.0, 1e-15)
	assert_close(stirling2(5, 2), 15.0, 1e-15)
	assert_close(stirling2(5, 3), 25.0, 1e-15)
	assert_close(stirling2(10, 5), 42525.0, 1e-10)
}

fn test_stirling2_edges() {
	assert_close(stirling2(5, 1), 1.0, 1e-15)
	assert_close(stirling2(5, 5), 1.0, 1e-15)
	assert stirling2(5, 0) == 0.0
	assert stirling2(0, 1) == 0.0
}

fn test_stirling2_domains() {
	assert stirling2(-1, 0) == 0.0
	assert stirling2(5, 6) == 0.0
	assert math.is_nan(stirling2(200, 3))
}
