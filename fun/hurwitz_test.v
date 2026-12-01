module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_hurwitz_zeta_reference_values() {
	assert_close(hurwitz_zeta(2.0, 1.0), math.pi * math.pi / 6.0, 1e-12)
	assert_close(hurwitz_zeta(2.0, 0.5), math.pi * math.pi / 2.0, 1e-12)
	assert_close(hurwitz_zeta(3.0, 2.0), 1.202056903159594 - 1.0, 1e-11)
}

fn test_hurwitz_zeta_domains() {
	assert math.is_nan(hurwitz_zeta(1.0, 1.0))
	assert math.is_nan(hurwitz_zeta(2.0, 0.0))
	assert math.is_nan(hurwitz_zeta(-1.0, 1.0))
	assert math.is_nan(hurwitz_zeta(math.nan(), 1.0))
}
