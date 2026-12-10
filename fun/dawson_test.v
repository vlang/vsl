module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_dawson_reference_values() {
	assert_close(dawson(0.0), 0.0, 1e-15)
	assert_close(dawson(0.5), 0.424436383489929, 1e-10)
	assert_close(dawson(1.0), 0.5380795069127684, 1e-10)
	assert_close(dawson(2.0), 0.301340388923792, 1e-10)
}

fn test_dawson_oddness() {
	assert_close(dawson(-1.0), -dawson(1.0), 1e-15)
}

fn test_dawson_domains() {
	assert math.is_nan(dawson(math.nan()))
	assert math.is_nan(dawson(math.inf(1)))
}

// Regression tests from CodeRabbit review: F(x) ~ 1/(2x) * sum_k
// (2k-1)!!/(2x^2)^k for |x| > 5, with absolute tolerance 1e-10.
fn test_dawson_asymptotic_reference_values() {
	assert_close(dawson(5.001), 0.10211273824867609, 1e-10)
	assert_close(dawson(6.0), 0.08454268897454385, 1e-10)
	assert_close(dawson(10.0), 0.05025384718759853, 1e-10)
	assert_close(dawson(20.0), 0.02503136792640367, 1e-10)
	assert_close(dawson(50.0), 0.01000200120120168, 1e-10)
}

// The series region |x| <= 5 supports absolute error <= 1e-6; the worst
// case is at the boundary (~4.5e-7), where alternating-term cancellation peaks.
fn test_dawson_series_bound_near_boundary() {
	assert_close(dawson(4.0), 0.12934800123600512, 1e-8)
	assert_close(dawson(5.0), 0.10213407442427684, 1e-6)
	// Reference computed at 60 decimal digits; the alternating series was only
	// accurate to ~2.2e-6 here.
	assert_close(dawson(4.99413), 0.10225950225238694, 1e-12)
}

fn test_dawson_oddness_at_branch_boundary() {
	assert_close(dawson(-5.5), -dawson(5.5), 1e-15)
}
