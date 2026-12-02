module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_logsumexp_reference_values() {
	assert_close(logsumexp([0.0]), 0.0, 1e-15)
	assert_close(logsumexp([0.0, 0.0]), math.log(2.0), 1e-15)
	assert_close(logsumexp([1000.0, 1000.0]), 1000.0 + math.log(2.0), 1e-12)
	assert_close(logsumexp([1.0, 2.0, 3.0]), math.log(math.exp(1.0) + math.exp(2.0) + math.exp(3.0)), 1e-14)
}

fn test_logaddexp_reference_values() {
	assert_close(logaddexp(0.0, 0.0), math.log(2.0), 1e-15)
	assert_close(logaddexp(1000.0, 1000.0), 1000.0 + math.log(2.0), 1e-12)
	assert_close(logaddexp(0.0, math.inf(-1)), 0.0, 1e-15)
}

fn test_logsumexp_domains() {
	assert math.is_inf(logsumexp([]), -1)
	assert math.is_nan(logsumexp([math.nan()]))
	assert math.is_inf(logsumexp([math.inf(1)]), 1)
	assert math.is_nan(logaddexp(math.nan(), 0.0))
}
