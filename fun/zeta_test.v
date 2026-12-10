module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_zeta_reference_values() {
	assert_close(zeta(2.0), math.pi * math.pi / 6.0, 1e-12)
	assert_close(zeta(4.0), math.pow(math.pi, 4.0) / 90.0, 1e-12)
	assert_close(zeta(0.0), -0.5, 1e-12)
	assert_close(zeta(-1.0), -1.0 / 12.0, 1e-12)
	assert_close(zeta(3.0), 1.202056903159594, 1e-10)
	assert_close(zeta(0.5), -1.4603545088095868, 1e-9)
}

fn test_zeta_domains() {
	assert math.is_inf(zeta(1.0), 1)
	assert math.is_nan(zeta(math.nan()))
	assert math.is_nan(zeta(math.inf(1)))
}
