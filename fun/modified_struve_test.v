module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_modified_struve_reference_values() {
	assert_close(modified_struve(0, 0.0), 0.0, 1e-15)
	assert_close(modified_struve(0, 1.0), 0.7102431859378911, 1e-12)
	assert_close(modified_struve(0, 2.0), 1.9374337579914465, 1e-12)
	assert modified_struve(1, 1.0) > 0.0
}

fn test_modified_struve_parity() {
	assert_close(modified_struve(0, -1.0), -modified_struve(0, 1.0), 1e-15)
	assert_close(modified_struve(1, -1.0), modified_struve(1, 1.0), 1e-15)
}

fn test_modified_struve_domains() {
	assert math.is_nan(modified_struve(-1, 1.0))
	assert math.is_nan(modified_struve(2, 1.0))
	assert math.is_nan(modified_struve(0, math.nan()))
	assert math.is_nan(modified_struve(0, 31.0))
}
