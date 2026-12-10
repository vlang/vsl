module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_cauchy() {
	assert_close(cauchy_pdf(0.0, 0.0, 1.0)!, 1.0 / math.pi, 1e-14)
	assert_close(cauchy_cdf(0.0, 0.0, 1.0)!, 0.5, 1e-15)
	assert_close(cauchy_cdf(1.0, 0.0, 1.0)!, 0.75, 1e-15)
}

fn test_laplace() {
	assert_close(laplace_pdf(0.0, 0.0, 1.0)!, 0.5, 1e-15)
	assert_close(laplace_cdf(0.0, 0.0, 1.0)!, 0.5, 1e-15)
	assert_close(laplace_cdf(1.0, 0.0, 1.0)!, 1.0 - 0.5 / math.e, 1e-15)
}

fn test_logistic() {
	assert_close(logistic_pdf(0.0, 0.0, 1.0)!, 0.25, 1e-15)
	assert_close(logistic_cdf(0.0, 0.0, 1.0)!, 0.5, 1e-15)
	assert_close(logistic_cdf(1.0, 0.0, 1.0)!, 1.0 / (1.0 + math.exp(-1.0)), 1e-15)
}

fn test_cont_location_scale_domains() {
	if _ := cauchy_pdf(0.0, 0.0, 0.0) {
		assert false, 'expected error for scale=0'
	}
	if _ := laplace_cdf(math.nan(), 0.0, 1.0) {
		assert false, 'expected error for NaN x'
	}
	if _ := logistic_pdf(0.0, 0.0, -1.0) {
		assert false, 'expected error for negative scale'
	}
}
