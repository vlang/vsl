module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_legendre_reference_values() {
	assert_close(legendre(0, 0.5), 1.0, 1e-15)
	assert_close(legendre(1, 0.5), 0.5, 1e-15)
	assert_close(legendre(2, 0.5), -0.125, 1e-15)
	assert_close(legendre(3, 0.5), -0.4375, 1e-15)
	assert_close(legendre(4, 0.5), -0.2890625, 1e-15)
	assert_close(legendre(2, 0.0), -0.5, 1e-15)
	assert_close(legendre(3, 0.0), 0.0, 1e-15)
}

fn test_legendre_endpoints() {
	for n in 0 .. 12 {
		assert_close(legendre(n, 1.0), 1.0, 1e-14)
		expected := if n % 2 == 0 { 1.0 } else { -1.0 }
		assert_close(legendre(n, -1.0), expected, 1e-14)
	}
}

fn test_legendre_domains() {
	assert math.is_nan(legendre(-1, 0.5))
	assert math.is_nan(legendre(2, math.nan()))
	assert math.is_nan(legendre(2, math.inf(1)))
}

fn test_legendre_large_finite_input() {
	got := legendre(2, 1e154)
	assert !math.is_inf(got, 0), 'P_2(1e154) overflowed: ${got}'
	// P_2(x) = (3*x*x - 1)/2, which is 1.5e308 here and still finite.
	assert_close(got / 1.5e308, 1.0, 1e-12)
}

fn test_legendre_derivative_identity() {
	// (1 - x^2) P_n'(x) = n (P_{n-1}(x) - x P_n(x)).
	n := 5
	x := 0.3
	h := 1e-6
	derivative := (legendre(n, x + h) - legendre(n, x - h)) / (2.0 * h)
	expected := f64(n) * (legendre(n - 1, x) - x * legendre(n, x)) / (1.0 - x * x)
	assert_close(derivative, expected, 1e-7)
}
