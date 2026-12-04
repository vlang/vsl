module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_hypergeometric_pmf_cdf() {
	// N=4, K=2, n=2: P(X=0)=1/6, P(X=1)=4/6, P(X=2)=1/6
	assert_close(hypergeometric_pmf(0, 4, 2, 2)!, 1.0 / 6.0, 1e-14)
	assert_close(hypergeometric_pmf(1, 4, 2, 2)!, 4.0 / 6.0, 1e-14)
	assert_close(hypergeometric_pmf(2, 4, 2, 2)!, 1.0 / 6.0, 1e-14)
	assert_close(hypergeometric_cdf(0, 4, 2, 2)!, 1.0 / 6.0, 1e-14)
	assert_close(hypergeometric_cdf(1, 4, 2, 2)!, 5.0 / 6.0, 1e-14)
	assert_close(hypergeometric_cdf(2, 4, 2, 2)!, 1.0, 1e-14)
}

fn test_hypergeometric_domains() {
	if _ := hypergeometric_pmf(0, 4, 5, 2) {
		assert false, 'expected error for K>N'
	}
	if _ := hypergeometric_cdf(0, 4, 2, 5) {
		assert false, 'expected error for n>N'
	}
}
