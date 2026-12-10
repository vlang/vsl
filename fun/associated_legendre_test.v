module fun

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_associated_legendre_reference_values() {
	assert_close(associated_legendre(0, 0, 0.5), 1.0, 1e-15)
	assert_close(associated_legendre(2, 0, 0.5), -0.125, 1e-15)
	assert_close(associated_legendre(1, 1, 0.0), -1.0, 1e-15)
	assert_close(associated_legendre(1, 1, 0.5), -math.sqrt(0.75), 1e-14)
	assert_close(associated_legendre(2, 1, 0.5), -3.0 * 0.5 * math.sqrt(0.75), 1e-14)
	assert_close(associated_legendre(2, 2, 0.5), 2.25, 1e-14)
	assert_close(associated_legendre(3, 2, 0.5), 5.625, 1e-14)
}

fn test_associated_legendre_recurrence_loop() {
	// P_4^2(x) = 15 (1-x^2) (7x^2-1) / 4 exercises the general recurrence.
	assert_close(associated_legendre(4, 2, 0.5), 4.21875, 1e-13)
	assert_close(associated_legendre(3, 1, 0.5), -0.375 * math.sqrt(0.75), 1e-13)
}

fn test_associated_legendre_parity_identity() {
	// P_l^m(-x) = (-1)^(l+m) P_l^m(x)
	degrees := [3, 4, 5, 6]
	orders := [0, 2, 1, 3]
	for i, l in degrees {
		m := orders[i]
		sign := if (l + m) % 2 == 0 { 1.0 } else { -1.0 }
		for x in [0.2, 0.5, 0.8] {
			p := associated_legendre(l, m, x)
			pneg := associated_legendre(l, m, -x)
			assert math.abs(pneg - sign * p) <= 1e-12, 'l=${l} m=${m} x=${x}: ${pneg} vs ${sign * p}'
		}
	}
}

fn test_associated_legendre_recurrence_identity() {
	// (l+1-m) P_{l+1}^m = (2l+1) x P_l^m - (l+m) P_{l-1}^m
	for x in [0.2, 0.5, 0.8] {
		l := 5
		m := 2
		lhs := f64(l + 1 - m) * associated_legendre(l + 1, m, x)
		rhs := f64(2 * l + 1) * x * associated_legendre(l, m, x) - f64(l + m) * associated_legendre(l - 1, m, x)
		assert math.abs(lhs - rhs) <= 1e-12, 'x=${x}: ${lhs} vs ${rhs}'
	}
}

fn test_associated_legendre_large_order_diagonal() {
	// P_160^160(0.99) = 319!! * (1-0.99^2)^80 ~= 2.4861506416148826e195.
	ref := 2.486150641614882606e195
	got := associated_legendre(160, 160, 0.99)
	assert math.is_finite(got)
	assert math.abs(got - ref) <= 1e-12 * ref, 'got ${got}, expected ${ref}'
}

fn test_associated_legendre_diagonal_endpoints() {
	assert associated_legendre(160, 160, 1.0) == 0.0
	assert associated_legendre(160, 160, -1.0) == 0.0
}

fn test_associated_legendre_domains() {
	assert math.is_nan(associated_legendre(-1, 0, 0.5))
	assert math.is_nan(associated_legendre(2, 3, 0.5))
	assert math.is_nan(associated_legendre(2, 0, 1.5))
	assert math.is_nan(associated_legendre(2, 0, math.nan()))
}
