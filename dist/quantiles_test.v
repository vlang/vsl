module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_uniform_quantile() {
	assert_close(uniform_quantile(0.5, 2.0, 4.0)!, 3.0, 1e-15)
	assert_close(uniform_quantile(0.25, 0.0, 1.0)!, 0.25, 1e-15)
}

fn test_exponential_quantile() {
	assert_close(exponential_quantile(0.5, 1.0)!, math.log(2.0), 1e-15)
	assert_close(exponential_quantile(0.5, 2.0)!, math.log(2.0) / 2.0, 1e-15)
}

fn test_cauchy_quantile() {
	assert_close(cauchy_quantile(0.5, 0.0, 1.0)!, 0.0, 1e-15)
	assert_close(cauchy_quantile(0.75, 0.0, 1.0)!, 1.0, 1e-15)
	assert_close(cauchy_quantile(0.25, 1.0, 2.0)!, -1.0, 1e-15)
}

fn test_logistic_quantile() {
	assert_close(logistic_quantile(0.5, 0.0, 1.0)!, 0.0, 1e-15)
	assert_close(logistic_quantile(0.75, 0.0, 1.0)!, math.log(3.0), 1e-15)
}

fn test_laplace_quantile() {
	assert_close(laplace_quantile(0.5, 0.0, 1.0)!, 0.0, 1e-15)
	assert_close(laplace_quantile(0.75, 0.0, 1.0)!, math.log(2.0), 1e-15)
	assert_close(laplace_quantile(0.25, 0.0, 1.0)!, -math.log(2.0), 1e-15)
}

fn test_quantiles_domains() {
	if _ := uniform_quantile(1.0, 0.0, 1.0) {
		assert false, 'expected error for p=1'
	}
	if _ := exponential_quantile(0.5, 0.0) {
		assert false, 'expected error for rate=0'
	}
	if _ := cauchy_quantile(0.5, 0.0, -1.0) {
		assert false, 'expected error for negative scale'
	}
	if _ := logistic_quantile(math.nan(), 0.0, 1.0) {
		assert false, 'expected error for NaN p'
	}
	if _ := laplace_quantile(0.0, 0.0, 1.0) {
		assert false, 'expected error for p=0'
	}
}
