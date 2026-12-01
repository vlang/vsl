module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_laguerre_reference_values() {
	assert_close(laguerre(0, 0.5), 1.0, 1e-15)
	assert_close(laguerre(1, 0.5), 0.5, 1e-15)
	assert_close(laguerre(2, 0.5), (0.25 - 2.0 + 2.0) / 2.0, 1e-15)
	assert_close(laguerre(2, 0.0), 1.0, 1e-15)
	assert_close(laguerre(3, 0.0), 1.0, 1e-15)
}

fn test_laguerre_domains() {
	assert math.is_nan(laguerre(-1, 0.5))
	assert math.is_nan(laguerre(2, math.nan()))
	assert math.is_nan(laguerre(2, math.inf(1)))
}
