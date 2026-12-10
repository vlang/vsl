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

fn test_fractional_bessel_rejects_negative_order() {
	bessel_jv(-0.5, 1.0) or {
		return
	}
	assert false, 'expected a negative order to be rejected'
}

fn test_fractional_bessel_rejects_negative_argument() {
	bessel_jv(0.5, -1.0) or {
		return
	}
	assert false, 'expected a negative argument to be rejected'
}

fn test_fractional_bessel_rejects_nan_order() {
	bessel_iv(math.nan(), 1.0) or {
		return
	}
	assert false, 'expected a non-finite order to be rejected'
}

fn test_fractional_bessel_rejects_infinite_argument() {
	bessel_iv(0.5, math.inf(1)) or {
		return
	}
	assert false, 'expected a non-finite argument to be rejected'
}

fn test_fractional_bessel_moderate_argument_accuracy() {
	// The old power series lost ~10 digits near x = 24 to cancellation.
	assert math.abs(bessel_jv(10.0, 24.0)! - (-0.167713345680919887)) < 1e-12
	assert math.abs(bessel_jv(20.0, 24.0)! - 0.161912651664495289) < 1e-12
	assert math.abs(bessel_jv(10.0, 20.0)! - 0.186482558023945083) < 1e-12
	assert math.abs(bessel_jv(20.0, 20.0)! - 0.164747773775326532) < 1e-12
	assert math.abs(bessel_jv(10.0, 15.0)! - (-0.090071811047659054)) < 1e-12
	assert math.abs(bessel_jv(20.0, 15.0)! - 0.007360234079223485) < 1e-12
}

fn test_fractional_bessel_large_order_accuracy() {
	// Asymptotic expansion diverges when x is not much larger than order².
	assert math.abs(bessel_jv(10.0, 25.0)! - (-0.075179843948523284)) < 1e-12
	large := bessel_jv(100.0, 30.0)!
	assert math.abs(large / 4.578801528175245e-42 - 1.0) < 1e-12
	assert math.abs(bessel_jv(10.0, 30.0)! - (-0.129876893998588768)) < 1e-12
	assert math.abs(bessel_jv(20.0, 30.0)! - 0.004831019993404065) < 1e-12
	assert math.abs(bessel_jv(10.0, 26.0)! - 0.071159022626588004) < 1e-12
	assert math.abs(bessel_jv(20.0, 26.0)! - (-0.070410866445588093)) < 1e-12
}

fn test_fractional_bessel_asymptotic_branch_accuracy() {
	// Hankel's expansion needs its alternating coefficients to converge to the
	// right value even when order is small.
	assert math.abs(bessel_jv(0.0, 30.0)! - (-0.086367983581040211)) < 1e-12
	assert math.abs(bessel_jv(1.0, 30.0)! - (-0.118751062616622937)) < 1e-12
	assert math.abs(bessel_jv(0.0, 50.0)! - 0.055812327669251815) < 1e-12
}

fn test_bessel_yv_half_integer_matches_spherical() {
	for x in [f64(0.5), 1.0, 4.0, 9.0] {
		for n in 0 .. 3 {
			expected := math.sqrt(2.0 * x / math.pi) * spherical_bessel_yn(n, x)
			assert math.abs(bessel_yv(f64(n) + 0.5, x)! - expected) < 1e-11
		}
	}
}

fn test_bessel_yv_large_argument_asymptotic() {
	for n in 0 .. 3 {
		x := 30.0
		expected := math.sqrt(2.0 * x / math.pi) * spherical_bessel_yn(n, x)
		assert math.abs(bessel_yv(f64(n) + 0.5, x)! - expected) < 1e-12
	}
}

fn test_bessel_yv_recurrence() {
	for order in [f64(1.3), 2.6, 3.7] {
		x := 3.0
		left := bessel_yv(order - 1.0, x)! + bessel_yv(order + 1.0, x)!
		right := 2.0 * order / x * bessel_yv(order, x)!
		assert math.abs(left - right) < 1e-9
	}
}

fn test_bessel_yv_wronskian() {
	for order in [f64(0.5), 1.3, 2.6] {
		x := 5.0
		left := bessel_jv(order, x)! * bessel_yv(order + 1.0, x)! -
			bessel_jv(order + 1.0, x)! * bessel_yv(order, x)!
		assert math.abs(left + 2.0 / (math.pi * x)) < 1e-9
	}
}

fn test_bessel_kv_half_integer_matches_spherical() {
	for x in [f64(0.5), 1.0, 4.0, 10.0] {
		for n in 0 .. 3 {
			expected := math.sqrt(math.pi * x / 2.0) * spherical_bessel_kn(n, x)
			assert math.abs(bessel_kv(f64(n) + 0.5, x)! - expected) < 1e-11
		}
	}
}

fn test_bessel_kv_large_argument_asymptotic() {
	x := 30.0
	for n in 0 .. 3 {
		expected := math.sqrt(math.pi * x / 2.0) * spherical_bessel_kn(n, x)
		assert math.abs(bessel_kv(f64(n) + 0.5, x)! - expected) < 1e-12
	}
}

fn test_bessel_kv_recurrence() {
	for order in [f64(1.3), 2.6, 3.7] {
		x := 3.0
		left := bessel_kv(order - 1.0, x)! - bessel_kv(order + 1.0, x)!
		right := -(2.0 * order / x) * bessel_kv(order, x)!
		assert math.abs(left - right) < 1e-9
	}
}

fn test_bessel_yv_kv_reject_integer_orders() {
	bessel_yv(2.0, 1.0) or {
		return
	}
	assert false, 'expected an integer order to be rejected'
}

fn test_bessel_kv_rejects_integer_orders() {
	bessel_kv(1.0, 1.0) or {
		return
	}
	assert false, 'expected an integer order to be rejected'
}

fn test_bessel_yv_rejects_zero_argument() {
	bessel_yv(0.5, 0.0) or {
		return
	}
	assert false, 'expected a zero argument to be rejected'
}

fn test_bessel_kv_rejects_negative_argument() {
	bessel_kv(0.5, -1.0) or {
		return
	}
	assert false, 'expected a negative argument to be rejected'
}
