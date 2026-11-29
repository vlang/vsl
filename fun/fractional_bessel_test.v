module fun

import math

fn test_fractional_bessel_matches_reference_values() {
	assert math.abs(bessel_jv(0.5, 1.0)! - 0.671396707141803) < 1e-12
	assert math.abs(bessel_jv(1.5, 1.0)! - 0.240297839123427) < 1e-12
	assert math.abs(bessel_jv(2.5, 2.0)! - 0.223924531468916) < 1e-12
	assert math.abs(bessel_jv(0.5, 5.0)! + 0.342167984798144) < 1e-12
}

fn test_fractional_bessel_matches_integer_orders() {
	assert math.abs(bessel_jv(0.0, 1.0)! - 0.765197686557967) < 1e-12
	assert math.abs(bessel_jv(1.0, 1.0)! - 0.440050585744934) < 1e-12
	assert math.abs(bessel_jv(2.0, 2.0)! - 0.352834028615638) < 1e-12
	assert bessel_jv(0.0, 0.0)! == 1.0
	assert bessel_jv(3.0, 0.0)! == 0.0
}

fn test_fractional_bessel_half_order_identity() {
	for x in [f64(0.5), 1.0, 3.0, 8.0] {
		expected := math.sqrt(2.0 / (math.pi * x)) * math.sin(x)
		assert math.abs(bessel_jv(0.5, x)! - expected) < 1e-11
	}
	for x in [f64(0.5), 1.0, 3.0] {
		expected := math.sqrt(2.0 / (math.pi * x)) * (math.sin(x) / x - math.cos(x))
		assert math.abs(bessel_jv(1.5, x)! - expected) < 1e-11
	}
}

fn test_fractional_bessel_recurrence() {
	for order in [f64(1.5), 2.5, 3.5] {
		x := 4.0
		left := bessel_jv(order - 1.0, x)! + bessel_jv(order + 1.0, x)!
		right := 2.0 * order / x * bessel_jv(order, x)!
		assert math.abs(left - right) < 1e-9
	}
}

fn test_fractional_bessel_large_argument() {
	value := bessel_jv(0.5, 30.0)!
	// J_{1/2}(x) = sqrt(2/(pi*x)) * sin(x) is exact, so it is a better
	// large-argument reference than the cancelling power series.
	exact := math.sqrt(2.0 / (math.pi * 30.0)) * math.sin(30.0)
	assert math.abs(value - exact) < 1e-12
}

fn test_modified_fractional_bessel_reference() {
	assert math.abs(bessel_iv(0.0, 1.0)! - 1.266065877752008) < 1e-12
	assert math.abs(bessel_iv(1.0, 1.0)! - 0.565159103992485) < 1e-12
	assert math.abs(bessel_iv(0.5, 1.0)! - 0.937674888245488) < 1e-12
	assert math.abs(bessel_iv(2.0, 2.0)! - 0.688948447698738) < 1e-12
	assert bessel_iv(0.0, 0.0)! == 1.0
}

fn test_fractional_bessel_rejects_invalid_inputs() {
	bessel_jv(-0.5, 1.0) or {
		return
	}
	assert false, 'expected a negative order to be rejected'
	bessel_jv(0.5, -1.0) or {
		return
	}
	assert false, 'expected a negative argument to be rejected'
	bessel_iv(math.nan(), 1.0) or {
		return
	}
	assert false, 'expected a non-finite order to be rejected'
	bessel_iv(0.5, math.inf(1)) or {
		return
	}
	assert false, 'expected a non-finite argument to be rejected'
}
