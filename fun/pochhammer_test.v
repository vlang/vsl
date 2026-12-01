module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_pochhammer_reference_values() {
	assert_close(pochhammer(1.0, 0), 1.0, 1e-15)
	assert_close(pochhammer(1.0, 5), 120.0, 1e-15)
	assert_close(pochhammer(2.0, 3), 24.0, 1e-15)
	assert_close(pochhammer(0.5, 3), 1.875, 1e-15)
	assert_close(pochhammer(-1.0, 3), 0.0, 1e-15)
}

fn test_pochhammer_domains() {
	assert math.is_nan(pochhammer(1.0, -1))
	assert math.is_nan(pochhammer(math.nan(), 2))
	assert math.is_nan(pochhammer(math.inf(1), 2))
}
