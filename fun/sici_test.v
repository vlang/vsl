module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_sici_reference_values() {
	assert_close(si(0.0), 0.0, 1e-15)
	assert_close(si(1.0), 0.946083070367183, 1e-12)
	assert_close(si(2.0), 1.6054129768026948, 1e-12)
	assert_close(ci(1.0), 0.33740392290096813, 1e-10)
	assert_close(ci(2.0), 0.4229808287748649, 1e-10)
}

fn test_si_oddness() {
	assert_close(si(-1.0), -si(1.0), 1e-15)
}

fn test_sici_domains() {
	assert math.is_nan(si(math.nan()))
	assert math.is_nan(si(math.inf(1)))
	assert math.is_nan(ci(math.nan()))
	assert math.is_inf(ci(0.0), -1)
}
