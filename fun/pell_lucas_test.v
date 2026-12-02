module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_pell_lucas_reference_values() {
	assert_close(pell_lucas(0), 2.0, 1e-15)
	assert_close(pell_lucas(1), 2.0, 1e-15)
	assert_close(pell_lucas(2), 6.0, 1e-15)
	assert_close(pell_lucas(3), 14.0, 1e-15)
	assert_close(pell_lucas(4), 34.0, 1e-15)
	assert_close(pell_lucas(5), 82.0, 1e-15)
	assert_close(pell_lucas(10), 6726.0, 1e-15)
}

fn test_pell_lucas_domains() {
	assert math.is_nan(pell_lucas(-1))
}
