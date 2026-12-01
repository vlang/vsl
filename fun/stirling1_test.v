module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_stirling1_reference_values() {
	assert_close(stirling1(0, 0), 1.0, 1e-15)
	assert_close(stirling1(3, 1), 2.0, 1e-15)
	assert_close(stirling1(3, 2), -3.0, 1e-15)
	assert_close(stirling1(3, 3), 1.0, 1e-15)
	assert_close(stirling1(5, 2), -50.0, 1e-15)
	assert_close(stirling1(5, 3), 35.0, 1e-15)
	assert_close(stirling1(10, 5), -269325.0, 1e-10)
}

fn test_stirling1_edges() {
	assert_close(stirling1(5, 1), 24.0, 1e-15)
	assert_close(stirling1(5, 5), 1.0, 1e-15)
	assert stirling1(5, 0) == 0.0
}

fn test_stirling1_domains() {
	assert stirling1(-1, 0) == 0.0
	assert stirling1(5, 6) == 0.0
	assert math.is_nan(stirling1(200, 3))
}
