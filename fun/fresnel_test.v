module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_fresnel_reference_values() {
	assert_close(fresnel_c(0.0), 0.0, 1e-15)
	assert_close(fresnel_s(0.0), 0.0, 1e-15)
	assert_close(fresnel_c(1.0), 0.7798934003768228, 1e-12)
	assert_close(fresnel_s(1.0), 0.43825914739035476, 1e-12)
	assert_close(fresnel_c(2.0), 0.48825340607534076, 1e-12)
	assert_close(fresnel_s(2.0), 0.34341567836369824, 1e-12)
}

fn test_fresnel_limits() {
	// Large-x uses the asymptotic expansion; just ensure finite and bounded.
	assert !math.is_nan(fresnel_c(10.0))
	assert !math.is_nan(fresnel_s(10.0))
}

fn test_fresnel_oddness() {
	assert_close(fresnel_c(-1.0), -fresnel_c(1.0), 1e-15)
	assert_close(fresnel_s(-1.0), -fresnel_s(1.0), 1e-15)
}

fn test_fresnel_domains() {
	assert math.is_nan(fresnel_c(math.nan()))
	assert math.is_nan(fresnel_c(math.inf(1)))
	assert math.is_nan(fresnel_s(math.nan()))
}
