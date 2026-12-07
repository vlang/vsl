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

fn test_gegenbauer_identity_values() {
	for x in [f64(-0.75), 0.25, 0.5] {
		// C_n^{1/2} = P_n (Legendre), C_n^1 = U_n (Chebyshev second kind).
		assert_close(gegenbauer(2, 0.5, x), 1.5 * x * x - 0.5, 1e-14)
		assert_close(gegenbauer(2, 1.0, x), 4.0 * x * x - 1.0, 1e-14)
		assert_close(gegenbauer(3, 1.0, x), 8.0 * x * x * x - 4.0 * x, 1e-14)
	}
}

fn test_gegenbauer_branches() {
	assert_close(gegenbauer(0, 1e308, 0.0), 1.0, 0.0)
	assert_close(gegenbauer(1, 2.5, 0.25), 1.25, 1e-15)
	assert_close(gegenbauer(3, 0.0, 0.5), 0.0, 0.0)
}

fn test_gegenbauer_domains() {
	assert math.is_nan(gegenbauer(-1, 1.0, 0.5))
	assert math.is_nan(gegenbauer(2, math.nan(), 0.5))
	assert math.is_nan(gegenbauer(2, math.inf(1), 0.5))
	assert math.is_nan(gegenbauer(2, 1.0, math.nan()))
	assert math.is_nan(gegenbauer(2, 1.0, math.inf(1)))
}

fn test_gegenbauer_overflow_regressions() {
	assert gegenbauer(1, 1e308, 0.0) == 0.0
	assert_close(gegenbauer(2, 1e308, 0.0), -1e308, 1e292)
	assert math.abs(gegenbauer(2, 1e-20, 0.0) - (-1e-20)) <= 1e-40
	assert math.is_finite(gegenbauer(2, 0.5, 1e154))
	near_minus_one := -1.0 + math.pow(2.0, -53.0)
	x := math.pow(2.0, 27.0)
	assert_close(gegenbauer(2, near_minus_one, x), 3.0 * near_minus_one, 1e-13)
}
