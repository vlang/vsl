module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_motzkin_reference_values() {
	assert_close(motzkin(0), 1.0, 1e-15)
	assert_close(motzkin(1), 1.0, 1e-15)
	assert_close(motzkin(2), 2.0, 1e-15)
	assert_close(motzkin(3), 4.0, 1e-15)
	assert_close(motzkin(4), 9.0, 1e-15)
	assert_close(motzkin(5), 21.0, 1e-15)
	assert_close(motzkin(10), 2188.0, 1e-10)
}

fn test_motzkin_domains() {
	assert math.is_nan(motzkin(-1))
	assert math.is_nan(motzkin(26))
}
