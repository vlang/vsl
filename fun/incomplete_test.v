module fun

import math

fn test_incomplete_gamma_matches_analytic_cases() {
	for x in [f64(0.25), 1.0, 2.5, 6.0] {
		assert math.abs(gammainc(1.0, x)! - (1.0 - math.exp(-x))) < 1e-12
		assert math.abs(gammaincc(1.0, x)! - math.exp(-x)) < 1e-12
		assert math.abs(gammainc(2.0, x)! - (1.0 - (1.0 + x) * math.exp(-x))) < 1e-11
		assert math.abs(gammainc(0.5, x)! - math.erf(math.sqrt(x))) < 1e-11
	}
}

fn test_incomplete_gamma_complements_and_recurrence() {
	for shape in [f64(0.5), 1.0, 2.0, 3.5] {
		for x in [f64(0.5), 2.0, 5.0] {
			p := gammainc(shape, x)!
			q := gammaincc(shape, x)!
			assert math.abs(p + q - 1.0) < 1e-10
			next_p := gammainc(shape + 1.0, x)!
			correction := math.pow(x, shape) * math.exp(-x) / gamma(shape + 1.0)
			assert math.abs(next_p - (p - correction)) < 1e-10
		}
	}
}

fn test_incomplete_gamma_boundaries() {
	assert gammainc(2.0, 0.0)! == 0.0
	assert gammaincc(2.0, 0.0)! == 1.0
	assert math.abs(gammainc(2.0, 200.0)! - 1.0) < 1e-12
	assert math.abs(gammaincc(2.0, 200.0)!) < 1e-12
}

fn test_incomplete_beta_matches_polynomial_cases() {
	for x in [f64(0.1), 0.35, 0.5, 0.8] {
		assert math.abs(betainc(1.0, 1.0, x)! - x) < 1e-12
		assert math.abs(betainc(2.0, 1.0, x)! - x * x) < 1e-12
		expected := 6.0 * x * x - 8.0 * x * x * x + 3.0 * x * x * x * x
		assert math.abs(betainc(2.0, 3.0, x)! - expected) < 1e-12
	}
}

fn test_incomplete_beta_symmetry_and_edges() {
	assert betainc(2.0, 3.0, 0.0)! == 0.0
	assert betainc(2.0, 3.0, 1.0)! == 1.0
	for x in [f64(0.2), 0.5, 0.75] {
		left := betainc(2.0, 3.0, x)!
		right := betainc(3.0, 2.0, 1.0 - x)!
		assert math.abs(left + right - 1.0) < 1e-11
	}
}

fn test_incomplete_rejects_invalid_inputs() {
	gammainc(0.0, 1.0) or {
		return
	}
	assert false, 'expected a zero gamma shape to be rejected'
	gammaincc(1.0, -1.0) or {
		return
	}
	assert false, 'expected a negative x to be rejected'
	betainc(1.0, 1.0, 1.5) or {
		return
	}
	assert false, 'expected x > 1 to be rejected'
	betainc(0.0, 1.0, 0.5) or {
		return
	}
	assert false, 'expected a zero beta parameter to be rejected'
}
