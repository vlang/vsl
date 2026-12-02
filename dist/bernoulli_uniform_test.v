module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_bernoulli() {
	assert_close(bernoulli_pmf(0, 0.3)!, 0.7, 1e-15)
	assert_close(bernoulli_pmf(1, 0.3)!, 0.3, 1e-15)
	assert_close(bernoulli_cdf(0, 0.3)!, 0.7, 1e-15)
	assert_close(bernoulli_cdf(1, 0.3)!, 1.0, 1e-15)
}

fn test_discrete_uniform() {
	assert_close(discrete_uniform_pmf(2, 1, 6)!, 1.0 / 6.0, 1e-15)
	assert_close(discrete_uniform_cdf(2, 1, 6)!, 2.0 / 6.0, 1e-15)
	assert discrete_uniform_cdf(0, 1, 6)! == 0.0
	assert discrete_uniform_cdf(7, 1, 6)! == 1.0
}

fn test_bernoulli_uniform_domains() {
	if _ := bernoulli_pmf(2, 0.5) {
		assert false, 'expected error for k=2'
	}
	if _ := bernoulli_cdf(0, 1.5) {
		assert false, 'expected error for p>1'
	}
	if _ := discrete_uniform_pmf(0, 1, 6) {
		assert false, 'expected error for k<low'
	}
}
