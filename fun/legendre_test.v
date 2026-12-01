module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_legendre_reference_values() {
	assert_close(legendre(0, 0.5), 1.0, 1e-15)
	assert_close(legendre(1, 0.5), 0.5, 1e-15)
	assert_close(legendre(2, 0.5), -0.125, 1e-15)
	assert_close(legendre(3, 0.5), -0.4375, 1e-15)
	assert_close(legendre(4, 0.5), -0.2890625, 1e-15)
	assert_close(legendre(2, 0.0), -0.5, 1e-15)
	assert_close(legendre(3, 0.0), 0.0, 1e-15)
}

fn test_legendre_endpoints() {
	for n in 0 .. 12 {
		assert_close(legendre(n, 1.0), 1.0, 1e-14)
		expected := if n % 2 == 0 { 1.0 } else { -1.0 }
		assert_close(legendre(n, -1.0), expected, 1e-14)
	}
}

fn test_legendre_domains() {
	assert math.is_nan(legendre(-1, 0.5))
	assert math.is_nan(legendre(2, math.nan()))
	assert math.is_nan(legendre(2, math.inf(1)))
}
