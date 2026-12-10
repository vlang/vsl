module stats

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_skewness_reference_values() {
	// Symmetric sample has zero skewness
	assert_close(skewness([-2.0, -1.0, 0.0, 1.0, 2.0])!, 0.0, 1e-15)
	// [0,0,0,1] skewness = sqrt(4/3) ~= 1.1547005383792515
	assert_close(skewness([0.0, 0.0, 0.0, 1.0])!, 1.1547005383792515, 1e-14)
}

fn test_excess_kurtosis_reference_values() {
	// Four-point sample [-3,-1,1,3]: m2=5, m4=41 => 41/25 - 3 = -1.36
	assert_close(excess_kurtosis([-3.0, -1.0, 1.0, 3.0])!, -1.36, 1e-14)
}

fn test_moments_domains() {
	if _ := skewness([1.0, 2.0]) {
		assert false, 'expected error for fewer than 3 values'
	}
	if _ := excess_kurtosis([1.0, 2.0, 3.0]) {
		assert false, 'expected error for fewer than 4 values'
	}
	if _ := skewness([1.0, math.nan(), 3.0]) {
		assert false, 'expected error for NaN value'
	}
}
