module stats

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_covariance() {
	x := [1.0, 2.0, 3.0, 4.0]
	y := [2.0, 4.0, 6.0, 8.0]
	assert_close(covariance(x, y)!, 2.5, 1e-15)
	assert_close(sample_covariance(x, y)!, 10.0 / 3.0, 1e-15)
}

fn test_pearson_correlation() {
	x := [1.0, 2.0, 3.0, 4.0]
	assert_close(pearson_correlation(x, [2.0, 4.0, 6.0, 8.0])!, 1.0, 1e-15)
	assert_close(pearson_correlation(x, [8.0, 6.0, 4.0, 2.0])!, -1.0, 1e-15)
}

fn test_covariance_domains() {
	if _ := covariance([1.0], [1.0, 2.0]) {
		assert false, 'expected error for unequal lengths'
	}
	if _ := covariance([], []) {
		assert false, 'expected error for empty samples'
	}
	if _ := pearson_correlation([1.0], [1.0]) {
		assert false, 'expected error for fewer than 2 observations'
	}
}
