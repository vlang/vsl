module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_mersenne_reference_values() {
	assert_close(mersenne(0), 0.0, 1e-15)
	assert_close(mersenne(1), 1.0, 1e-15)
	assert_close(mersenne(2), 3.0, 1e-15)
	assert_close(mersenne(3), 7.0, 1e-15)
	assert_close(mersenne(5), 31.0, 1e-15)
	assert_close(mersenne(10), 1023.0, 1e-15)
	assert_close(mersenne(20), 1048575.0, 1e-15)
}

fn test_mersenne_domains() {
	assert math.is_nan(mersenne(-1))
	assert math.is_nan(mersenne(63))
}
