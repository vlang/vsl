module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_tetranacci_reference_values() {
	assert_close(tetranacci(0), 0.0, 1e-15)
	assert_close(tetranacci(1), 0.0, 1e-15)
	assert_close(tetranacci(2), 0.0, 1e-15)
	assert_close(tetranacci(3), 1.0, 1e-15)
	assert_close(tetranacci(4), 1.0, 1e-15)
	assert_close(tetranacci(5), 2.0, 1e-15)
	assert_close(tetranacci(8), 15.0, 1e-15)
	assert_close(tetranacci(9), 29.0, 1e-15)
	assert_close(tetranacci(10), 56.0, 1e-15)
}

fn test_tetranacci_domains() {
	assert math.is_nan(tetranacci(-1))
}
