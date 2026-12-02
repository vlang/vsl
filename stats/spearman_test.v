module stats

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_ranks() {
	r := ranks([3.0, 1.0, 2.0])!
	assert_close(r[0], 3.0, 1e-15)
	assert_close(r[1], 1.0, 1e-15)
	assert_close(r[2], 2.0, 1e-15)
	// ties get average rank
	rt := ranks([1.0, 1.0, 2.0])!
	assert_close(rt[0], 1.5, 1e-15)
	assert_close(rt[1], 1.5, 1e-15)
	assert_close(rt[2], 3.0, 1e-15)
}

fn test_spearman_correlation() {
	x := [1.0, 2.0, 3.0, 4.0]
	assert_close(spearman_correlation(x, [10.0, 20.0, 30.0, 40.0])!, 1.0, 1e-15)
	assert_close(spearman_correlation(x, [40.0, 30.0, 20.0, 10.0])!, -1.0, 1e-15)
}

fn test_spearman_domains() {
	if _ := ranks([]) {
		assert false, 'expected error for empty sample'
	}
	if _ := spearman_correlation([1.0], [1.0]) {
		assert false, 'expected error for fewer than 2 observations'
	}
}
