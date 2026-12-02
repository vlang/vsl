module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_tribonacci_reference_values() {
	assert_close(tribonacci(0), 0.0, 1e-15)
	assert_close(tribonacci(1), 1.0, 1e-15)
	assert_close(tribonacci(2), 1.0, 1e-15)
	assert_close(tribonacci(3), 2.0, 1e-15)
	assert_close(tribonacci(4), 4.0, 1e-15)
	assert_close(tribonacci(5), 7.0, 1e-15)
	assert_close(tribonacci(10), 149.0, 1e-15)
}

fn test_tribonacci_domains() {
	assert math.is_nan(tribonacci(-1))
}
