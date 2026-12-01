module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_associated_legendre_reference_values() {
	assert_close(associated_legendre(0, 0, 0.5), 1.0, 1e-15)
	assert_close(associated_legendre(2, 0, 0.5), -0.125, 1e-15)
	assert_close(associated_legendre(1, 1, 0.0), -1.0, 1e-15)
	assert_close(associated_legendre(1, 1, 0.5), -math.sqrt(0.75), 1e-14)
	assert_close(associated_legendre(2, 1, 0.5), -3.0 * 0.5 * math.sqrt(0.75), 1e-14)
	assert_close(associated_legendre(2, 2, 0.5), 2.25, 1e-14)
	assert_close(associated_legendre(3, 2, 0.5), 5.625, 1e-14)
}

fn test_associated_legendre_domains() {
	assert math.is_nan(associated_legendre(-1, 0, 0.5))
	assert math.is_nan(associated_legendre(2, 3, 0.5))
	assert math.is_nan(associated_legendre(2, 0, 1.5))
	assert math.is_nan(associated_legendre(2, 0, math.nan()))
}
