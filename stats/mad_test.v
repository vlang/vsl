module stats

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_median_absolute_deviation() {
	// [1,2,3,4,5] median=3, deviations [2,1,0,1,2], median deviation=1
	assert_close(median_absolute_deviation([1.0, 2.0, 3.0, 4.0, 5.0])!, 1.0, 1e-15)
	assert_close(median_absolute_deviation([2.0, 2.0, 2.0])!, 0.0, 1e-15)
}

fn test_standard_error() {
	// sample stddev of [1,2,3] is 1, so standard error = 1/sqrt(3)
	assert_close(standard_error([1.0, 2.0, 3.0])!, 1.0 / math.sqrt(3.0), 1e-15)
}

fn test_mad_domains() {
	if _ := median_absolute_deviation([]) {
		assert false, 'expected error for empty sample'
	}
	if _ := standard_error([1.0]) {
		assert false, 'expected error for fewer than 2 observations'
	}
}
