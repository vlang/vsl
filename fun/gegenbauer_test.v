module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_gegenbauer_reference_values() {
	assert_close(gegenbauer(0, 1.0, 0.5), 1.0, 1e-15)
	assert_close(gegenbauer(1, 1.0, 0.5), 1.0, 1e-15)
	assert_close(gegenbauer(2, 0.5, 0.5), -0.125, 1e-15)
	assert_close(gegenbauer(2, 1.0, 0.5), 0.0, 1e-15)
	assert_close(gegenbauer(3, 1.0, 0.5), -1.0, 1e-15)
}

fn test_gegenbauer_domains() {
	assert math.is_nan(gegenbauer(-1, 1.0, 0.5))
	assert math.is_nan(gegenbauer(2, math.nan(), 0.5))
	assert math.is_nan(gegenbauer(2, 1.0, math.nan()))
}

fn test_gegenbauer_overflow_regressions() {
	assert gegenbauer(1, 1e308, 0.0) == 0.0
	assert math.abs(gegenbauer(2, 1e-20, 0.0) - (-1e-20)) <= 1e-40
	assert math.is_finite(gegenbauer(2, 0.5, 1e154))
}
