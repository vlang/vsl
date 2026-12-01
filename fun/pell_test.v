module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_pell_reference_values() {
	assert_close(pell(0), 0.0, 1e-15)
	assert_close(pell(1), 1.0, 1e-15)
	assert_close(pell(2), 2.0, 1e-15)
	assert_close(pell(3), 5.0, 1e-15)
	assert_close(pell(4), 12.0, 1e-15)
	assert_close(pell(5), 29.0, 1e-15)
	assert_close(pell(10), 2378.0, 1e-15)
}

fn test_pell_domains() {
	assert math.is_nan(pell(-1))
}
