module stats

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_kendall_tau_b() {
	x := [1.0, 2.0, 3.0, 4.0]
	assert_close(kendall_tau_b(x, [10.0, 20.0, 30.0, 40.0])!, 1.0, 1e-15)
	assert_close(kendall_tau_b(x, [40.0, 30.0, 20.0, 10.0])!, -1.0, 1e-15)
	assert_close(kendall_tau_b(x, x)!, 1.0, 1e-15)
}

fn test_kendall_domains() {
	if _ := kendall_tau_b([1.0], [1.0]) {
		assert false, 'expected error for fewer than 2 observations'
	}
	if _ := kendall_tau_b([1.0, 2.0], [1.0]) {
		assert false, 'expected error for unequal lengths'
	}
}
