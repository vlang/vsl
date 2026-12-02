module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_padovan_reference_values() {
	assert_close(padovan(0), 1.0, 1e-15)
	assert_close(padovan(1), 1.0, 1e-15)
	assert_close(padovan(2), 1.0, 1e-15)
	assert_close(padovan(3), 2.0, 1e-15)
	assert_close(padovan(4), 2.0, 1e-15)
	assert_close(padovan(5), 3.0, 1e-15)
	assert_close(padovan(10), 12.0, 1e-15)
}

fn test_padovan_domains() {
	assert math.is_nan(padovan(-1))
}
