module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_probabilists_hermite_reference_values() {
	assert_close(probabilists_hermite(0, 0.5), 1.0, 1e-15)
	assert_close(probabilists_hermite(1, 0.5), 0.5, 1e-15)
	assert_close(probabilists_hermite(2, 0.5), -0.75, 1e-15)
	assert_close(probabilists_hermite(3, 0.5), -1.375, 1e-15)
	assert_close(probabilists_hermite(4, 0.5), 1.5625, 1e-15)
}

fn test_probabilists_hermite_domains() {
	assert math.is_nan(probabilists_hermite(-1, 0.5))
	assert math.is_nan(probabilists_hermite(2, math.nan()))
	assert math.is_nan(probabilists_hermite(2, math.inf(1)))
}

fn test_probabilists_hermite_zero_parity() {
	assert probabilists_hermite(303, 0.0) == 0.0
}
