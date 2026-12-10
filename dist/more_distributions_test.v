module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_f_distribution() {
	// F(2,2) pdf at 1 = 1/4, cdf at 1 = 0.5
	assert_close(f_pdf(1.0, 2.0, 2.0)!, 0.25, 1e-12)
	assert_close(f_cdf(1.0, 2.0, 2.0)!, 0.5, 1e-12)
}

fn test_lognormal() {
	// LogNormal(0,1) cdf at 1 = 0.5, pdf at 1 = 1/sqrt(2pi)
	assert_close(lognormal_cdf(1.0, 0.0, 1.0)!, 0.5, 1e-15)
	assert_close(lognormal_pdf(1.0, 0.0, 1.0)!, 1.0 / math.sqrt(2.0 * math.pi), 1e-14)
}

fn test_weibull() {
	// Weibull(1,1) is exponential(1)
	assert_close(weibull_pdf(1.0, 1.0, 1.0)!, math.exp(-1.0), 1e-14)
	assert_close(weibull_cdf(1.0, 1.0, 1.0)!, 1.0 - math.exp(-1.0), 1e-14)
}

fn test_more_distributions_domains() {
	if _ := f_pdf(0.0, 2.0, 2.0) {
		assert false, 'expected error for x=0'
	}
	if _ := lognormal_cdf(0.0, 0.0, 1.0) {
		assert false, 'expected error for x=0'
	}
	if _ := weibull_cdf(-1.0, 1.0, 1.0) {
		assert false, 'expected error for negative x'
	}
}
