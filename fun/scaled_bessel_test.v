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
}

fn test_scaled_bessel_i0e_large_x() {
	asym := 1.0 / math.sqrt(2.0 * math.pi * 1000.0)
	assert math.is_finite(bessel_i0e(1000.0))
	assert_close(bessel_i0e(1000.0), asym, 2e-6)
}

fn test_scaled_bessel_i1e_large_x() {
	assert math.is_finite(bessel_i1e(1000.0))
	assert math.is_finite(bessel_i1e(-1000.0))
	assert bessel_i1e(1000.0) > 0.0
	assert bessel_i1e(-1000.0) < 0.0
}

fn test_scaled_bessel_k0e_large_x() {
	// K0e(x) ~ sqrt(pi/(2x)) * (1 - 1/(8x)) for large x.
	asym := math.sqrt(math.pi / (2.0 * 1000.0)) * (1.0 - 1.0 / 8000.0)
	assert math.is_finite(bessel_k0e(1000.0))
	assert_close(bessel_k0e(1000.0), asym, 1e-7)
}

fn test_scaled_bessel_k1e_large_x() {
	assert math.is_finite(bessel_k1e(1000.0))
}

fn test_scaled_bessel_i1e_domains() {
	assert math.is_nan(bessel_i1e(math.nan()))
	assert math.is_nan(bessel_i1e(math.inf(1)))
	assert math.is_nan(bessel_i1e(math.inf(-1)))
	assert math.is_finite(bessel_i1e(0.0))
	assert math.abs(bessel_i1e(0.0)) <= 1e-15
	assert bessel_i1e(2.0) > 0.0
	assert bessel_i1e(-2.0) < 0.0
	assert_close(bessel_i1e(-1.0), -bessel_i1e(1.0), 1e-15)
}

fn test_scaled_bessel_wronskian() {
	// I0(x) K1(x) + I1(x) K0(x) = 1/x; the exponential factors cancel.
	for x in [1.0, 10.0, 100.0] {
		lhs := bessel_i0e(x) * bessel_k1e(x) + bessel_i1e(x) * bessel_k0e(x)
		assert math.abs(lhs - 1.0 / x) <= 1e-11 / x, 'x=${x}: got ${lhs}'
	}
}

fn test_scaled_bessel_domains() {
	assert math.is_nan(bessel_i0e(math.nan()))
	assert math.is_nan(bessel_i0e(math.inf(1)))
	assert math.is_nan(bessel_k0e(0.0))
	assert math.is_nan(bessel_k1e(-1.0))
}
