module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_dirichlet_eta_reference_values() {
	assert_close(dirichlet_eta(1.0), math.log(2.0), 1e-12)
	assert_close(dirichlet_eta(2.0), math.pi * math.pi / 12.0, 1e-12)
	assert_close(dirichlet_eta(3.0), 0.75 * 1.202056903159594, 1e-10)
	assert_close(dirichlet_eta(4.0), 7.0 * math.pow(math.pi, 4.0) / 720.0, 1e-11)
}

fn test_dirichlet_eta_domains() {
	assert math.is_nan(dirichlet_eta(0.0))
	assert math.is_nan(dirichlet_eta(-1.0))
	assert math.is_nan(dirichlet_eta(math.nan()))
	assert math.is_nan(dirichlet_eta(math.inf(1)))
}
