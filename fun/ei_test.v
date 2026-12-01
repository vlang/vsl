module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_ei_reference_values() {
	assert_close(ei(1.0), 1.8951178163559368, 1e-12)
	assert_close(ei(2.0), 4.95423435600189, 1e-9)
	assert_close(e1(1.0), 0.21938393439552029, 1e-12)
	assert_close(e1(2.0), 0.04890051070806112, 1e-12)
}

fn test_ei_finite() {
	// Ei is not odd; just check finite
	assert !math.is_nan(ei(-1.0))
}

fn test_ei_domains() {
	assert math.is_inf(ei(0.0), -1)
	assert math.is_nan(ei(math.nan()))
	assert math.is_nan(e1(0.0))
	assert math.is_nan(e1(-1.0))
}
