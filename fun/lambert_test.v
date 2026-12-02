module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_lambert_w0_reference_values() {
	assert_close(lambert_w0(0.0), 0.0, 1e-15)
	assert_close(lambert_w0(1.0), 0.5671432904097838, 1e-14)
	assert_close(lambert_w0(math.e), 1.0, 1e-14)
	assert_close(lambert_w0(-1.0 / math.e), -1.0, 1e-14)
	assert_close(lambert_w0(10.0), 1.7455280027406994, 1e-13)
	assert_close(lambert_w0(-0.1), -0.11183255915896297, 1e-13)
	// round trip
	assert_close(lambert_w0(2.0) * math.exp(lambert_w0(2.0)), 2.0, 1e-14)
}

fn test_lambert_wm1_reference_values() {
	assert_close(lambert_wm1(-1.0 / math.e), -1.0, 1e-14)
	assert_close(lambert_wm1(-0.1), -3.57715206395727, 1e-12)
	assert_close(lambert_wm1(-0.01), -6.472775124394005, 1e-12)
	// round trip
	w := lambert_wm1(-0.1)
	assert_close(w * math.exp(w), -0.1, 1e-12)
}

fn test_lambert_w0_domains() {
	assert math.is_nan(lambert_w0(-1.0))
	assert math.is_nan(lambert_w0(math.nan()))
}

fn test_lambert_wm1_domains() {
	assert math.is_nan(lambert_wm1(1.0))
	assert math.is_nan(lambert_wm1(0.0))
	assert math.is_nan(lambert_wm1(-1.0))
	assert math.is_nan(lambert_wm1(math.nan()))
}

fn test_lambert_w0_large_finite_input() {
	x := 1e200
	w := lambert_w0(x)
	assert !math.is_inf(w, 0), 'expected a finite W_0(1e200), got ${w}'
	round_trip := w * math.exp(w) / x
	assert_close(round_trip, 1.0, 1e-12)
}

fn test_lambert_wm1_small_negative_input() {
	x := -1e-100
	w := lambert_wm1(x)
	assert w < -230.0, 'lower branch did not reach its root: W_-1(${x})=${w}'
	round_trip := w * math.exp(w) / x
	assert_close(round_trip, 1.0, 1e-9)
}
