module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_normal_quantile_reference_values() {
	assert_close(normal_quantile(0.5), 0.0, 1e-15)
	assert_close(normal_quantile(0.975), 1.959963984540054, 1e-12)
	assert_close(normal_quantile(0.025), -1.959963984540054, 1e-12)
	assert_close(normal_quantile(0.001), -3.090232306167813, 1e-11)
	assert_close(normal_quantile(0.99), 2.3263478740408408, 1e-11)
}

fn test_normal_quantile_round_trip() {
	for p in [1e-6, 0.01, 0.1, 0.3, 0.5, 0.7, 0.9, 0.99, 1.0 - 1e-6] {
		x := normal_quantile(p)
		cdf := 0.5 * math.erfc(-x / math.sqrt(2.0))
		assert math.abs(cdf - p) < 1e-12, 'p=${p} cdf=${cdf}'
	}
}

fn test_normal_quantile_domains() {
	assert math.is_nan(normal_quantile(0.0))
	assert math.is_nan(normal_quantile(1.0))
	assert math.is_nan(normal_quantile(-0.1))
	assert math.is_nan(normal_quantile(math.nan()))
}
