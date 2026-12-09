module stats

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_geometric_mean() {
	assert_close(geometric_mean([1.0, 4.0])!, 2.0, 1e-15)
	assert_close(geometric_mean([2.0, 8.0, 4.0])!, 4.0, 1e-14)
}

fn test_harmonic_mean() {
	// harmonic mean of 1 and 3 is 1.5
	assert_close(harmonic_mean([1.0, 3.0])!, 1.5, 1e-15)
	assert_close(harmonic_mean([2.0, 2.0, 2.0])!, 2.0, 1e-15)
}

fn test_weighted_mean() {
	assert_close(weighted_mean([1.0, 3.0], [1.0, 1.0])!, 2.0, 1e-15)
	assert_close(weighted_mean([1.0, 3.0], [3.0, 1.0])!, 1.5, 1e-15)
}

fn test_means_domains() {
	if _ := geometric_mean([]) {
		assert false, 'expected error for empty sample'
	}
	if _ := geometric_mean([1.0, 0.0]) {
		assert false, 'expected error for non-positive value'
	}
	if _ := harmonic_mean([-1.0, 2.0]) {
		assert false, 'expected error for negative value'
	}
	if _ := weighted_mean([1.0, 2.0], [0.0, 0.0]) {
		assert false, 'expected error for zero total weight'
	}
}

fn test_means_overflow_regressions() {
	assert_close(harmonic_mean([1e-308, 1e-308])!, 1e-308, 1e-324)
	assert_close(weighted_mean([1e308], [2.0])!, 1e308, 1e292)
	assert_close(weighted_mean([1.0, 1.0], [1e308, 1e308])!, 1.0, 1e-15)
	// Huge weights must not overflow the running total, and opposite values
	// must not overflow the incremental update.
	assert_close(weighted_mean([1.0, 3.0], [1e308, 1e308])!, 2.0, 1e-15)
	assert_close(weighted_mean([1e308, -1e308], [1.0, 1.0])!, 0.0, 1e-15)
}
