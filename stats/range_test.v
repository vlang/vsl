module stats

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_data_range() {
	assert_close(data_range([1.0, 5.0, 3.0])!, 4.0, 1e-15)
	assert_close(data_range([2.0, 2.0, 2.0])!, 0.0, 1e-15)
}

fn test_interquartile_range() {
	// [1,2,3,4,5,6,7,8]: Q1=2.75, Q3=6.25 => IQR=3.5
	assert_close(interquartile_range([1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0])!, 3.5, 1e-15)
}

fn test_range_domains() {
	if _ := data_range([]) {
		assert false, 'expected error for empty sample'
	}
	if _ := interquartile_range([1.0, math.nan()]) {
		assert false, 'expected error for NaN value'
	}
}
