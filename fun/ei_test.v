module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_ei_reference_values() {
	assert_close(ei(1.0), 1.8951178163559368, 1e-12)
	assert_close(ei(2.0), 4.95423435600189, 1e-9)
	assert_close(e1(1.0), 0.21938393439552029, 1e-12)
	assert_close(e1(2.0), 0.04890051070806112, 1e-12)
}

fn test_ei_finite() {
	// Ei is not odd; just check finite
	assert !math.is_nan(ei(-1.0))
}

fn test_ei_domains() {
	assert math.is_inf(ei(0.0), -1)
	assert math.is_nan(ei(math.nan()))
	assert math.is_nan(e1(0.0))
	assert math.is_nan(e1(-1.0))
}

fn assert_close_rel(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance * math.abs(expected), 'got ${actual}, expected ${expected}'
}

// Regression tests from CodeRabbit review: reference values on both sides of
// the method switch, including the previously inaccurate region just above 8.
fn test_ei_large_positive_references() {
	assert_close_rel(ei(8.0), 440.3798995348383, 1e-12)
	assert_close_rel(ei(8.001), 440.7526823528876, 1e-10)
	assert_close_rel(ei(10.0), 2492.2289762418778, 1e-10)
	assert_close_rel(ei(16.0), 595560.998670837, 1e-10)
	assert_close_rel(ei(32.0), 2550043566357.787, 1e-10)
	assert_close_rel(ei(40.0), 6039718263611241.6, 1e-10)
	assert_close_rel(ei(100.0), 2.71555274485388e41, 1e-10)
}

fn test_e1_large_positive_references() {
	assert_close_rel(e1(8.0), 3.76656228439249e-5, 1e-10)
	assert_close_rel(e1(8.001), 3.762371359370129e-5, 1e-10)
	assert_close_rel(e1(10.0), 4.156968929685325e-6, 1e-10)
	assert_close_rel(e1(16.0), 6.640487249441043e-9, 1e-10)
	assert_close_rel(e1(32.0), 3.840961801225067e-16, 1e-10)
	assert_close_rel(e1(40.0), 1.036773261451657e-19, 1e-10)
}

// Ei(x) does not overflow when the final result is still representable.
fn test_ei_no_premature_overflow() {
	assert_close_rel(ei(710.0), 3.1509156882062014e305, 1e-12)
	assert !math.is_nan(ei(710.0))
	assert math.is_inf(ei(720.0), 1)
}

// The identity Ei(-x) = -E1(x) for x > 0 also fixes negative-input accuracy
// just past the series boundary.
fn test_ei_negative_identity_and_reference() {
	assert_close(ei(-1.0), -0.21938393439552027, 1e-12)
	assert_close(ei(-8.001), -3.762371359370129e-5, 1e-10)
	for x in [1.0, 2.0, 8.0, 8.001, 10.0, 20.0] {
		assert_close_rel(ei(-x), -e1(x), 1e-12)
	}
}

// Recurrence/differential identity: d/dx Ei(x) = exp(x)/x.
fn test_ei_derivative_recurrence() {
	x := 2.0
	h := 1e-5
	derivative := (ei(x + h) - ei(x - h)) / (2.0 * h)
	assert_close_rel(derivative, math.exp(x) / x, 1e-6)
}
