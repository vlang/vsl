module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_bell_number_reference_values() {
	assert_close(bell_number(0), 1.0, 1e-15)
	assert_close(bell_number(1), 1.0, 1e-15)
	assert_close(bell_number(2), 2.0, 1e-15)
	assert_close(bell_number(3), 5.0, 1e-15)
	assert_close(bell_number(4), 15.0, 1e-15)
	assert_close(bell_number(5), 52.0, 1e-15)
	assert_close(bell_number(10), 115975.0, 1e-10)
}

fn test_bell_number_domains() {
	assert math.is_nan(bell_number(-1))
	assert math.is_nan(bell_number(26))
}
