module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_bernoulli_reference_values() {
	assert_close(bernoulli(0), 1.0, 1e-15)
	assert_close(bernoulli(1), -0.5, 1e-15)
	assert_close(bernoulli(2), 1.0 / 6.0, 1e-15)
	assert_close(bernoulli(4), -1.0 / 30.0, 1e-15)
	assert_close(bernoulli(6), 1.0 / 42.0, 1e-15)
	assert_close(bernoulli(8), -1.0 / 30.0, 1e-15)
	assert_close(bernoulli(10), 5.0 / 66.0, 1e-15)
	assert_close(bernoulli(12), -691.0 / 2730.0, 1e-13)
}

fn test_bernoulli_odd_indices() {
	for n in 3 .. 30 {
		if n % 2 == 1 {
			assert bernoulli(n) == 0.0
		}
	}
}

fn test_bernoulli_domains() {
	assert math.is_nan(bernoulli(-1))
	assert math.is_nan(bernoulli(31))
}
