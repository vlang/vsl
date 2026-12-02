module stats

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_proportion_confidence_interval() {
	ci := proportion_confidence_interval(50, 100, 0.95)!
	assert_close(ci.estimate, 0.5, 1e-15)
	assert ci.lower > 0.39
	assert ci.upper < 0.61
	assert_close(ci.confidence, 0.95, 1e-15)
}

fn test_proportion_ci_domains() {
	if _ := proportion_confidence_interval(5, 0, 0.95) {
		assert false, 'expected error for n=0'
	}
	if _ := proportion_confidence_interval(10, 5, 0.95) {
		assert false, 'expected error for x>n'
	}
	if _ := proportion_confidence_interval(5, 10, 0.0) {
		assert false, 'expected error for confidence=0'
	}
}
