module stats

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_mode() {
	assert_close(mode([1.0, 2.0, 2.0, 3.0])!, 2.0, 1e-15)
	// tie: smallest value wins
	assert_close(mode([1.0, 1.0, 2.0, 2.0])!, 1.0, 1e-15)
}

fn test_trimmed_mean() {
	// trimming 25% from [1,2,3,4,5,6,7,8] leaves [3,4,5,6]
	assert_close(trimmed_mean([1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0], 0.25)!, 4.5, 1e-15)
	assert_close(trimmed_mean([1.0, 2.0, 3.0], 0.0)!, 2.0, 1e-15)
}

fn test_mode_domains() {
	if _ := mode([]) {
		assert false, 'expected error for empty sample'
	}
	if _ := trimmed_mean([1.0, 2.0], 0.5) {
		assert false, 'expected error for proportion=0.5'
	}
}
