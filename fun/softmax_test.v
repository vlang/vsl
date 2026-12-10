module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_softmax_reference_values() {
	s := softmax([1.0, 2.0, 3.0])
	mut sum := 0.0
	for v in s {
		sum += v
	}
	assert_close(sum, 1.0, 1e-15)
	assert s[0] < s[1] && s[1] < s[2]
}

fn test_softmax_large_values() {
	s := softmax([1000.0, 1001.0])
	assert !math.is_nan(s[0])
	assert !math.is_inf(s[0], 0)
}

fn test_log_softmax() {
	ls := log_softmax([1.0, 2.0, 3.0])
	assert_close(ls[0] - ls[2], 1.0 - 3.0, 1e-14)
}

fn test_softmax_domains() {
	s := softmax([])
	assert s.len == 0
	n := softmax([1.0, math.nan()])
	assert math.is_nan(n[0])
}
