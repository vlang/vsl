module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_poisson_pmf_cdf() {
	assert_close(poisson_pmf(0, 2.0)!, math.exp(-2.0), 1e-14)
	assert_close(poisson_pmf(1, 2.0)!, 2.0 * math.exp(-2.0), 1e-14)
	assert_close(poisson_cdf(0, 2.0)!, math.exp(-2.0), 1e-14)
	assert_close(poisson_cdf(5, 2.0)!, 0.9834363915193856, 1e-12)
}

fn test_binomial_pmf_cdf() {
	assert_close(binomial_pmf(10, 5, 0.5)!, 252.0 / 1024.0, 1e-14)
	assert_close(binomial_pmf(2, 0, 0.5)!, 0.25, 1e-14)
	assert_close(binomial_cdf(10, 5, 0.5)!, 0.623046875, 1e-12)
	assert_close(binomial_cdf(10, 10, 0.5)!, 1.0, 1e-12)
}

fn test_discrete_domains() {
	if _ := poisson_pmf(-1, 1.0) {
		assert false, 'expected error for k<0'
	}
	if _ := poisson_cdf(0, 0.0) {
		assert false, 'expected error for lambda=0'
	}
	if _ := binomial_pmf(5, 6, 0.5) {
		assert false, 'expected error for k>n'
	}
	if _ := binomial_cdf(5, 0, 1.5) {
		assert false, 'expected error for p>1'
	}
}
