module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_polygamma_reference_values() {
	assert_close(polygamma(0, 1.0), digamma(1.0), 1e-14)
	assert_close(trigamma(1.0), math.pi * math.pi / 6.0, 1e-10)
	assert_close(trigamma(0.5), math.pi * math.pi / 2.0, 1e-10)
	assert_close(polygamma(2, 1.0), -2.0 * 1.202056903159594, 1e-9)
}

fn test_polygamma_domains() {
	assert math.is_nan(polygamma(-1, 1.0))
	assert math.is_nan(polygamma(1, 0.0))
	assert math.is_nan(polygamma(1, -1.0))
	assert math.is_nan(polygamma(1, math.nan()))
	assert math.is_nan(polygamma(1, math.inf(1)))
}
