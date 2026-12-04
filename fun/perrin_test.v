module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_perrin_reference_values() {
	assert_close(perrin(0), 3.0, 1e-15)
	assert_close(perrin(1), 0.0, 1e-15)
	assert_close(perrin(2), 2.0, 1e-15)
	assert_close(perrin(3), 3.0, 1e-15)
	assert_close(perrin(4), 2.0, 1e-15)
	assert_close(perrin(5), 5.0, 1e-15)
	assert_close(perrin(10), 17.0, 1e-15)
}

fn test_perrin_domains() {
	assert math.is_nan(perrin(-1))
}
