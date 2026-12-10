module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_geometric_pmf_cdf() {
	assert_close(geometric_pmf(0, 0.5)!, 0.5, 1e-15)
	assert_close(geometric_pmf(2, 0.5)!, 0.125, 1e-15)
	assert_close(geometric_cdf(0, 0.5)!, 0.5, 1e-15)
	assert_close(geometric_cdf(2, 0.5)!, 0.875, 1e-15)
}

fn test_negative_binomial_pmf_cdf() {
	// r=1 reduces to geometric
	assert_close(negative_binomial_pmf(2, 1, 0.5)!, geometric_pmf(2, 0.5)!, 1e-14)
	assert_close(negative_binomial_pmf(0, 2, 0.5)!, 0.25, 1e-15)
	assert_close(negative_binomial_cdf(0, 2, 0.5)!, 0.25, 1e-15)
}

fn test_geometric_nb_domains() {
	if _ := geometric_pmf(-1, 0.5) {
		assert false, 'expected error for k<0'
	}
	if _ := geometric_cdf(0, 0.0) {
		assert false, 'expected error for p=0'
	}
	if _ := negative_binomial_pmf(0, 0, 0.5) {
		assert false, 'expected error for r=0'
	}
	if _ := negative_binomial_cdf(1, 2, 1.5) {
		assert false, 'expected error for p>1'
	}
}
