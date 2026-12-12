module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_activations_reference_values() {
	assert_close(relu(-1.0), 0.0, 1e-15)
	assert_close(relu(2.0), 2.0, 1e-15)
	assert_close(leaky_relu(-2.0, 0.1), -0.2, 1e-15)
	assert_close(elu(0.0, 1.0), 0.0, 1e-15)
	assert_close(elu(-1.0, 1.0), math.exp(-1.0) - 1.0, 1e-14)
	assert_close(softplus(0.0), math.log(2.0), 1e-15)
	assert_close(gelu(0.0), 0.0, 1e-15)
	assert_close(silu(0.0), 0.0, 1e-15)
	assert_close(mish(0.0), 0.0, 1e-15)
}

fn test_activations_domains() {
	assert math.is_nan(relu(math.nan()))
	assert math.is_nan(gelu(math.inf(1)))
	assert math.is_nan(silu(math.nan()))
}
