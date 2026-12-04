module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_struve_reference_values() {
	assert_close(struve(0, 1.0), 0.5686566270482881, 1e-12)
	assert_close(struve(0, 2.0), 0.7908588495080964, 1e-12)
	assert struve(1, 1.0) > 0.0
}

fn test_struve_parity() {
	assert_close(struve(0, -1.0), -struve(0, 1.0), 1e-15)
	assert_close(struve(1, -1.0), struve(1, 1.0), 1e-15)
}

fn test_struve_domains() {
	assert math.is_nan(struve(-1, 1.0))
	assert math.is_nan(struve(2, 1.0))
	assert math.is_nan(struve(0, math.nan()))
	assert math.is_nan(struve(0, 31.0))
}
