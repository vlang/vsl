module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_chebyshev_reference_values() {
	assert_close(chebyshev_t(0, 0.5), 1.0, 1e-15)
	assert_close(chebyshev_t(1, 0.5), 0.5, 1e-15)
	assert_close(chebyshev_t(2, 0.5), -0.5, 1e-15)
	assert_close(chebyshev_t(3, 0.5), -1.0, 1e-15)
	assert_close(chebyshev_u(0, 0.5), 1.0, 1e-15)
	assert_close(chebyshev_u(1, 0.5), 1.0, 1e-15)
	assert_close(chebyshev_u(2, 0.5), 0.0, 1e-15)
}

fn test_chebyshev_endpoints() {
	for n in 0 .. 12 {
		assert_close(chebyshev_t(n, 1.0), 1.0, 1e-14)
		expected := if n % 2 == 0 { 1.0 } else { -1.0 }
		assert_close(chebyshev_t(n, -1.0), expected, 1e-14)
		assert_close(chebyshev_u(n, 1.0), f64(n + 1), 1e-14)
	}
}

fn test_chebyshev_domains() {
	assert math.is_nan(chebyshev_t(-1, 0.5))
	assert math.is_nan(chebyshev_u(-1, 0.5))
	assert math.is_nan(chebyshev_t(2, math.nan()))
	assert math.is_nan(chebyshev_t(2, math.inf(1)))
}
