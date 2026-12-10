module decimal

import math
import math.big

fn test_parse_and_format_round_trip() {
	values := ['0', '1', '-1', '123.45', '-0.001', '1e10', '1.5e-3', '+7', '.5', '5.', '000123.4500']
	expected := ['0', '1', '-1', '123.45', '-0.001', '10000000000', '0.0015', '7', '0.5', '5',
		'123.45']
	for index, text in values {
		value := Decimal.from_string(text)!
		assert value.to_string() == expected[index], '${text} -> ${value.to_string()}'
	}
}

fn test_decimal_arithmetic_is_exact() {
	tenth := Decimal.from_string('0.1')!
	fifth := Decimal.from_string('0.2')!
	sum := tenth.add(fifth)
	assert sum.equals(Decimal.from_string('0.3')!)
	assert sum.to_string() == '0.3'

	huge := Decimal.from_string('12345678901234567890.123456789')!
	product := huge.multiply(huge)
	quotient := product.divide(huge, Context{ precision: 40 })!
	assert quotient.equals(huge)

	assert Decimal.from_string('1.5')!.subtract(Decimal.from_string('2.25')!).to_string() == '-0.75'
}

fn test_decimal_division_and_rounding() {
	third := Decimal.one().divide(Decimal.from_int(3), Context{ precision: 5 })!
	assert third.to_string() == '0.33333'
	two_thirds := Decimal.from_int(2).divide(Decimal.from_int(3), Context{ precision: 5 })!
	assert two_thirds.to_string() == '0.66667'
	seventh := Decimal.one().divide(Decimal.from_int(7), Context{ precision: 10 })!
	assert seventh.to_string() == '0.1428571429'
	exact := Decimal.from_int(10).divide(Decimal.from_int(4), Context{ precision: 5 })!
	assert exact.to_string() == '2.5'

	assert Decimal.from_string('2.5')!.round_to(1, .half_even)!.to_string() == '2'
	assert Decimal.from_string('3.5')!.round_to(1, .half_even)!.to_string() == '4'
	assert Decimal.from_string('2.5')!.round_to(1, .half_up)!.to_string() == '3'
	assert Decimal.from_string('-2.5')!.round_to(1, .floor)!.to_string() == '-3'
	assert Decimal.from_string('-2.5')!.round_to(1, .ceiling)!.to_string() == '-2'
}

fn test_decimal_compare() {
	assert Decimal.from_string('10.0')!.compare(Decimal.from_string('10')!) == 0
	assert Decimal.from_string('-1.5')!.compare(Decimal.from_string('0.5')!) == -1
	assert Decimal.from_string('2.5e3')!.compare(Decimal.from_string('2499')!) == 1
}

fn test_decimal_to_f64() {
	assert math.abs(Decimal.from_string('1.5')!.to_f64() - 1.5) < 1e-15
	assert math.abs(Decimal.from_string('1e10')!.to_f64() - 1e10) < 1.0
	assert Decimal.from_string('-0.25')!.to_f64() == -0.25
}

fn test_decimal_rejects_empty_input() {
	Decimal.from_string('') or {
		return
	}
	assert false, 'empty text should be rejected'
}

fn test_decimal_rejects_trailing_garbage() {
	Decimal.from_string('1.5x') or {
		return
	}
	assert false, 'trailing characters should be rejected'
}

fn test_decimal_rejects_division_by_zero() {
	Decimal.one().divide(Decimal.zero(), Context{ precision: 5 }) or {
		return
	}
	assert false, 'division by zero should be rejected'
}

fn test_decimal_rejects_invalid_precision() {
	Decimal.one().round_to(0, .half_even) or {
		return
	}
	assert false, 'zero precision should be rejected'
}

fn test_decimal_to_f64_handles_large_coeff_negative_exp_and_subnormals() {
	// (10^310 + 1) * 10^-310 == 1.0 + 1e-310 -> 1.0 (must not overflow to +Inf)
	coeff := big.integer_from_int(10).pow(u32(310)) + big.one_int
	val := Decimal.from_parts(coeff, -310)!
	assert val.to_f64() == 1.0

	// Valid f64 subnormals near 1e-323 / 5e-324 must not underflow prematurely to 0.0.
	subnormal := Decimal.from_string('12345e-327')!
	got_sub := subnormal.to_f64()
	assert got_sub > 0.0
	assert math.abs(got_sub - 1.2345e-323) <= 5e-324
	min_subnormal := Decimal.from_string('5e-324')!
	assert min_subnormal.to_f64() > 0.0

	// Out-of-range magnitudes map cleanly to signed infinities and zero.
	assert math.is_inf(Decimal.from_string('1e400')!.to_f64(), 1)
	assert math.is_inf(Decimal.from_string('-1e400')!.to_f64(), -1)
	assert Decimal.from_string('1e-400')!.to_f64() == 0.0
}

fn test_decimal_compare_handles_widely_separated_exponents() {
	huge := Decimal.from_string('1e600000')!
	tiny_neg := Decimal.from_string('-1e-600000')!
	tiny_pos := Decimal.from_string('1e-600000')!
	assert huge.compare(tiny_neg) == 1
	assert tiny_neg.compare(huge) == -1
	assert huge.compare(tiny_pos) == 1
	assert tiny_pos.compare(huge) == -1
	assert Decimal.from_string('-1e600000')!.compare(Decimal.from_string('-1e-600000')!) == -1
}

fn test_decimal_from_parts_rejects_post_normalization_exponent_overflow() {
	if _ := Decimal.from_parts(big.integer_from_int(100), 1_000_000) {
		assert false, 'expected post-normalization exponent overflow to return an error'
	}
}

fn test_decimal_from_string_rejects_exponent_underscores_and_overflow() {
	if _ := Decimal.from_string('1e1_0') {
		assert false, 'expected underscore in exponent to be rejected'
	}
	if _ := Decimal.from_string('100e1000000') {
		assert false, 'expected post-normalization exponent overflow to return an error'
	}
}

fn test_decimal_divide_rejects_out_of_range_exponent() {
	small := Decimal.from_string('1e-900000')!
	large := Decimal.from_string('1e900000')!
	if _ := small.divide(large, Context{ precision: 10 }) {
		assert false, 'expected out-of-range quotient exponent to return an error'
	}
}
