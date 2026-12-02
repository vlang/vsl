module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_triangular() {
	assert_close(triangular_pdf(0.5, 0.0, 1.0, 0.5)!, 2.0, 1e-15)
	assert_close(triangular_cdf(0.5, 0.0, 1.0, 0.5)!, 0.5, 1e-15)
	assert triangular_pdf(-0.1, 0.0, 1.0, 0.5)! == 0.0
	assert triangular_cdf(1.1, 0.0, 1.0, 0.5)! == 1.0
}

fn test_beta_prime() {
	// Beta prime(1,1): pdf(x) = 1/(1+x)^2, cdf(x) = x/(1+x)
	assert_close(beta_prime_pdf(1.0, 1.0, 1.0)!, 0.25, 1e-12)
	assert_close(beta_prime_cdf(1.0, 1.0, 1.0)!, 0.5, 1e-12)
}

fn test_triangular_domains() {
	if _ := triangular_pdf(0.5, 1.0, 0.0, 0.5) {
		assert false, 'expected error for a>=b'
	}
	if _ := beta_prime_pdf(1.0, 0.0, 1.0) {
		assert false, 'expected error for a=0'
	}
}
