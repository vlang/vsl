module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_hermite_reference_values() {
	assert_close(hermite(0, 0.5), 1.0, 1e-15)
	assert_close(hermite(1, 0.5), 1.0, 1e-15)
	// H_2 = 4x^2 - 2 = 4*0.25 - 2 = -1
	assert_close(hermite(2, 0.5), -1.0, 1e-15)
	assert_close(hermite(3, 0.5), 8.0 * 0.125 - 12.0 * 0.5, 1e-15) // 1 - 6 = -5
	assert_close(hermite(3, 0.5), -5.0, 1e-15)
	assert_close(hermite(4, 0.0), 12.0, 1e-15) // H_4(0)=12
}

fn test_hermite_domains() {
	assert math.is_nan(hermite(-1, 0.5))
	assert math.is_nan(hermite(2, math.nan()))
	assert math.is_nan(hermite(2, math.inf(1)))
}
