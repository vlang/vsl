module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_harmonic_reference_values() {
	assert_close(harmonic(0), 0.0, 1e-15)
	assert_close(harmonic(1), 1.0, 1e-15)
	assert_close(harmonic(2), 1.5, 1e-15)
	assert_close(harmonic(5), 2.283333333333333, 1e-14)
	assert_close(harmonic(10), 2.9289682539682538, 1e-14)
}

fn test_generalized_harmonic_reference_values() {
	assert_close(generalized_harmonic(0, 2), 0.0, 1e-15)
	assert_close(generalized_harmonic(5, 2), 1.4636111111111112, 1e-14)
	assert_close(generalized_harmonic(10, 1), harmonic(10), 1e-14)
}

fn test_harmonic_domains() {
	assert math.is_nan(harmonic(-1))
	assert math.is_nan(generalized_harmonic(-1, 2))
	assert math.is_nan(generalized_harmonic(5, 0))
}
