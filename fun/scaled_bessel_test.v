module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_scaled_bessel_reference_values() {
	assert_close(bessel_i0e(0.0), 1.0, 1e-14)
	assert_close(bessel_i1e(0.0), 0.0, 1e-14)
	assert_close(bessel_i0e(1.0), bessel_i0(1.0) / math.e, 1e-13)
	assert_close(bessel_i1e(1.0), bessel_i1(1.0) / math.e, 1e-13)
	assert_close(bessel_k0e(1.0), bessel_k0(1.0) * math.e, 1e-13)
	assert_close(bessel_k1e(1.0), bessel_k1(1.0) * math.e, 1e-13)
}

fn test_scaled_bessel_large_x() {
	// I0e(x) ~ 1/sqrt(2*pi*x) for large x
	assert math.abs(bessel_i0e(100.0) - 1.0 / math.sqrt(2.0 * math.pi * 100.0)) < 1e-4
	assert !math.is_inf(bessel_i0e(1000.0), 0)
}

fn test_scaled_bessel_domains() {
	assert math.is_nan(bessel_i0e(math.nan()))
	assert math.is_nan(bessel_i0e(math.inf(1)))
	assert math.is_nan(bessel_k0e(0.0))
	assert math.is_nan(bessel_k1e(-1.0))
}
