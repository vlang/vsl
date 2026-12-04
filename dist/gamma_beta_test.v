module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_gamma_pdf_cdf() {
	// Gamma(1,1) is exponential(1)
	assert_close(gamma_pdf(1.0, 1.0, 1.0)!, math.exp(-1.0), 1e-12)
	assert_close(gamma_cdf(1.0, 1.0, 1.0)!, 1.0 - math.exp(-1.0), 1e-12)
	// Gamma(2,1) pdf at 1 = 1/e
	assert_close(gamma_pdf(1.0, 2.0, 1.0)!, 1.0 / math.e, 1e-12)
}

fn test_beta_pdf_cdf() {
	// Beta(1,1) is uniform on (0,1)
	assert_close(beta_pdf(0.5, 1.0, 1.0)!, 1.0, 1e-12)
	assert_close(beta_cdf(0.5, 1.0, 1.0)!, 0.5, 1e-12)
	// Beta(2,1) pdf = 2x, cdf = x^2
	assert_close(beta_pdf(0.5, 2.0, 1.0)!, 1.0, 1e-12)
	assert_close(beta_cdf(0.5, 2.0, 1.0)!, 0.25, 1e-12)
}

fn test_gamma_beta_domains() {
	if _ := gamma_pdf(-1.0, 1.0, 1.0) {
		assert false, 'expected error for negative x'
	}
	if _ := gamma_cdf(1.0, 0.0, 1.0) {
		assert false, 'expected error for shape=0'
	}
	if _ := beta_pdf(1.0, 1.0, 1.0) {
		assert false, 'expected error for x=1'
	}
	if _ := beta_cdf(0.5, -1.0, 1.0) {
		assert false, 'expected error for a=-1'
	}
}
