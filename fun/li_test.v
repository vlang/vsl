module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_li_reference_values() {
	assert_close(li(0.0), 0.0, 1e-15)
	assert_close(li(2.0), 1.0451637801174928, 1e-9)
	assert_close(li(10.0), 6.165599809647588, 1e-6)
}

fn test_li_domains() {
	assert math.is_inf(li(1.0), -1)
	assert math.is_nan(li(-1.0))
	assert math.is_nan(li(math.nan()))
	assert math.is_nan(li(math.inf(1)))
}
