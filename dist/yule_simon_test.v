module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_yule_simon_reference_values() {
	// rho=1: P(X=k) = 1/(k(k+1)), survival at k = 1/(k+1)
	assert_close(yule_simon_pmf(1, 1.0)!, 0.5, 1e-14)
	assert_close(yule_simon_pmf(2, 1.0)!, 1.0 / 6.0, 1e-14)
	assert_close(yule_simon_cdf(1, 1.0)!, 0.5, 1e-14)
	assert_close(yule_simon_cdf(2, 1.0)!, 1.0 - 1.0 / 3.0, 1e-14)
}

fn test_yule_simon_domains() {
	if _ := yule_simon_pmf(0, 1.0) {
		assert false, 'expected error for k=0'
	}
	if _ := yule_simon_cdf(1, 0.0) {
		assert false, 'expected error for rho=0'
	}
}
