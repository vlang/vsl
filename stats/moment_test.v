module stats

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_central_moment() {
	// [1,2,3] mean=2, second central moment = 2/3
	assert_close(central_moment([1.0, 2.0, 3.0], 0)!, 1.0, 1e-15)
	assert_close(central_moment([1.0, 2.0, 3.0], 1)!, 0.0, 1e-15)
	assert_close(central_moment([1.0, 2.0, 3.0], 2)!, 2.0 / 3.0, 1e-15)
}

fn test_raw_moment() {
	assert_close(raw_moment([1.0, 2.0, 3.0], 1)!, 2.0, 1e-15)
	assert_close(raw_moment([1.0, 2.0, 3.0], 2)!, 14.0 / 3.0, 1e-15)
}

fn test_moment_domains() {
	if _ := central_moment([], 2) {
		assert false, 'expected error for empty sample'
	}
	if _ := raw_moment([1.0], -1) {
		assert false, 'expected error for negative k'
	}
}

fn test_moment_overflow_regressions() {
	assert math.is_finite(central_moment([1e308, 1e308], 2) or { 0.0 }) == true
	assert central_moment([1e308, 1e308], 2)! == 0.0
	assert math.is_finite(raw_moment([1e308, 1e308], 1)!)
	assert math.is_finite(central_moment([-1e154, 1e154], 2)!)
	// The mean itself must not overflow.
	assert central_moment([1.7e308, 1.7e308, 1.7e308], 1)! == 0.0
	// The power must not overflow before the average is formed.
	assert_close(raw_moment([1.5e154, 0.0], 2)!, 1.125e308, 1e294)
	assert math.is_finite(central_moment([2e154, 0.0, 0.0, 0.0], 2)!)
}
