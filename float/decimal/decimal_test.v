module decimal

import math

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
