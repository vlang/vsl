module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_euler_number_reference_values() {
	assert_close(euler_number(0), 1.0, 1e-15)
	assert_close(euler_number(2), -1.0, 1e-15)
	assert_close(euler_number(4), 5.0, 1e-15)
	assert_close(euler_number(6), -61.0, 1e-15)
	assert_close(euler_number(8), 1385.0, 1e-15)
	assert_close(euler_number(10), -50521.0, 1e-15)
	assert_close(euler_number(12), 2702765.0, 1e-15)
}

fn test_euler_number_domains() {
	assert math.is_nan(euler_number(1))
	assert math.is_nan(euler_number(-1))
	assert math.is_nan(euler_number(21))
}
