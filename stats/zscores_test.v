module stats

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_z_scores() {
	z := z_scores([1.0, 2.0, 3.0])!
	assert_close(z[0], -1.0, 1e-15)
	assert_close(z[1], 0.0, 1e-15)
	assert_close(z[2], 1.0, 1e-15)
}

fn test_coefficient_of_variation() {
	// sample stddev of [1,3] is sqrt(2), mean 2 => cv = sqrt(2)/2
	assert_close(coefficient_of_variation([1.0, 3.0])!, math.sqrt(2.0) / 2.0, 1e-15)
}

fn test_zscores_domains() {
	if _ := z_scores([1.0]) {
		assert false, 'expected error for fewer than 2 observations'
	}
	if _ := coefficient_of_variation([-1.0, 1.0]) {
		assert false, 'expected error for zero mean'
	}
}
