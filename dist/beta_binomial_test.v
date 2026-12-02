module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_beta_binomial_pmf_cdf() {
	// With a=b=1 the beta-binomial reduces to the discrete uniform on {0..n}.
	for k in 0 .. 5 {
		assert_close(beta_binomial_pmf(k, 5, 1.0, 1.0)!, 1.0 / 6.0, 1e-14)
	}
	assert_close(beta_binomial_cdf(5, 5, 1.0, 1.0)!, 1.0, 1e-14)
	assert_close(beta_binomial_cdf(2, 5, 1.0, 1.0)!, 0.5, 1e-14)
}

fn test_beta_binomial_domains() {
	if _ := beta_binomial_pmf(6, 5, 1.0, 1.0) {
		assert false, 'expected error for k>n'
	}
	if _ := beta_binomial_cdf(0, 5, 0.0, 1.0) {
		assert false, 'expected error for a=0'
	}
}
