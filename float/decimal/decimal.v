module decimal

import math
import math.big
import strconv

// max_exponent bounds exponent magnitudes so aligning two values can never
// allocate an unbounded power of ten.
const max_exponent = 1_000_000

// max_digits bounds the coefficient length accepted by from_string.
const max_digits = 1_000_000

// RoundingMode selects how an inexact result is rounded.
pub enum RoundingMode {
	half_even
	half_up
	half_down
	toward_zero
	away_from_zero
	floor
	ceiling
}

// Context carries the working precision (significant decimal digits) and the
// rounding mode used by inexact operations.
pub struct Context {
pub:
	precision int          = 34
	rounding  RoundingMode = .half_even
}

// Decimal is an exact decimal floating-point value: coefficient * 10^exponent,
// where the coefficient is an arbitrary-precision integer. Values are kept
// normalized (the coefficient has no trailing zero factors of ten), so
// insignificant trailing zeros are not preserved.
pub struct Decimal {
pub:
	coefficient big.Integer
	exponent    int
}

// zero returns the additive identity.
pub fn Decimal.zero() Decimal {
	return Decimal{
		coefficient: big.zero_int
		exponent:    0
	}
}

// one returns the multiplicative identity.
pub fn Decimal.one() Decimal {
	return Decimal{
		coefficient: big.one_int
		exponent:    0
	}
}

// from_int converts a platform integer exactly.
pub fn Decimal.from_int(value int) Decimal {
	return normalize(big.integer_from_int(value), 0)
}

fn ten_power(exponent int) big.Integer {
	if exponent < 0 || exponent > max_exponent {
		panic('decimal: power of ten exponent ${exponent} is out of range')
	}
	return big.integer_from_int(10).pow(u32(exponent))
}

fn digit_count(value big.Integer) int {
	if value == big.zero_int {
		return 1
	}
	return value.abs().str().len
}

fn checked_exponent(value i64) int {
	if value > i64(max_exponent) || value < -i64(max_exponent) {
		panic('decimal: exponent ${value} is out of range')
	}
	return int(value)
}

fn normalize(coefficient big.Integer, exponent int) Decimal {
	if coefficient == big.zero_int {
		return Decimal.zero()
	}
	sign := coefficient.signum
	mut magnitude := coefficient.abs()
	ten := big.integer_from_int(10)
	mut stripped := 0
	for {
		quotient, remainder := magnitude.div_mod(ten)
		if remainder != big.zero_int {
			break
		}
		magnitude = quotient
		stripped++
	}
	if sign < 0 {
		magnitude = magnitude.neg()
	}
	return Decimal{
		coefficient: magnitude
		exponent:    checked_exponent(i64(exponent) + i64(stripped))
	}
}

// from_parts builds a value from a coefficient and a base-10 exponent.
pub fn Decimal.from_parts(coefficient big.Integer, exponent int) !Decimal {
	if exponent > max_exponent || exponent < -max_exponent {
		return error('decimal: exponent ${exponent} is out of range')
	}
	return normalize(coefficient, exponent)
}

// from_string parses an optionally signed decimal literal with an optional
// fraction and exponent, such as `-12.5e-3`.
pub fn Decimal.from_string(text string) !Decimal {
	trimmed := text.trim_space()
	if trimmed.len == 0 {
		return error('decimal: empty input')
	}
	mut index := 0
	mut negative := false
	if trimmed[0] == `+` || trimmed[0] == `-` {
		negative = trimmed[0] == `-`
		index = 1
	}
	mut digits := []u8{}
	mut fraction_digits := 0
	mut seen_point := false
	mut seen_digit := false
	for index < trimmed.len {
		character := trimmed[index]
		if character >= `0` && character <= `9` {
			digits << character
			if seen_point {
				fraction_digits++
			}
			seen_digit = true
			index++
		} else if character == `.` && !seen_point {
			seen_point = true
			index++
		} else {
			break
		}
	}
	if !seen_digit {
		return error('decimal: no digits found in "${text}"')
	}
	if digits.len > max_digits {
		return error('decimal: coefficient exceeds ${max_digits} digits')
	}
	mut explicit_exponent := 0
	if index < trimmed.len && (trimmed[index] == `e` || trimmed[index] == `E`) {
		explicit_exponent = strconv.atoi(trimmed[index + 1..]) or {
			return error('decimal: invalid exponent in "${text}"')
		}
		index = trimmed.len
	}
	if index != trimmed.len {
		return error('decimal: unexpected trailing characters in "${text}"')
	}
	mut coefficient := big.integer_from_string(digits.bytestr())!
	if negative {
		coefficient = coefficient.neg()
	}
	exponent := i64(explicit_exponent) - i64(fraction_digits)
	if exponent > i64(max_exponent) || exponent < -i64(max_exponent) {
		return error('decimal: exponent ${exponent} is out of range')
	}
	return normalize(coefficient, int(exponent))
}

// is_zero reports whether the value is exactly zero.
pub fn (a Decimal) is_zero() bool {
	return a.coefficient == big.zero_int
}

// sign returns -1, 0, or 1.
pub fn (a Decimal) sign() int {
	return a.coefficient.signum
}

// negate returns the additive inverse.
pub fn (a Decimal) negate() Decimal {
	return normalize(a.coefficient.neg(), a.exponent)
}

// abs returns the absolute value.
pub fn (a Decimal) abs() Decimal {
	if a.coefficient.signum < 0 {
		return a.negate()
	}
	return a
}

// add returns the exact sum.
pub fn (a Decimal) add(b Decimal) Decimal {
	if a.exponent == b.exponent {
		return normalize(a.coefficient + b.coefficient, a.exponent)
	}
	if a.exponent > b.exponent {
		shift := a.exponent - b.exponent
		scaled := a.coefficient * ten_power(shift)
		return normalize(scaled + b.coefficient, b.exponent)
	}
	shift := b.exponent - a.exponent
	scaled := b.coefficient * ten_power(shift)
	return normalize(a.coefficient + scaled, a.exponent)
}

// subtract returns the exact difference.
pub fn (a Decimal) subtract(b Decimal) Decimal {
	return a.add(b.negate())
}

// multiply returns the exact product.
pub fn (a Decimal) multiply(b Decimal) Decimal {
	result_exponent := checked_exponent(i64(a.exponent) + i64(b.exponent))
	return normalize(a.coefficient * b.coefficient, result_exponent)
}

// compare orders two values, returning -1, 0, or 1.
pub fn (a Decimal) compare(b Decimal) int {
	if a.exponent == b.exponent {
		if a.coefficient == b.coefficient {
			return 0
		}
		return if a.coefficient < b.coefficient { -1 } else { 1 }
	}
	mut left := a.coefficient
	mut right := b.coefficient
	if a.exponent > b.exponent {
		left = left * ten_power(a.exponent - b.exponent)
	} else {
		right = right * ten_power(b.exponent - a.exponent)
	}
	if left == right {
		return 0
	}
	return if left < right { -1 } else { 1 }
}

// equals reports exact numeric equality.
pub fn (a Decimal) equals(b Decimal) bool {
	return a.compare(b) == 0
}

fn should_round_up(quotient big.Integer, remainder big.Integer, divisor big.Integer, mode RoundingMode, negative bool) bool {
	if remainder == big.zero_int {
		return false
	}
	comparison := (remainder * big.integer_from_int(2)).abs_cmp(divisor)
	return match mode {
		.half_even { comparison > 0 || (comparison == 0 && quotient.is_odd()) }
		.half_up { comparison >= 0 }
		.half_down { comparison > 0 }
		.toward_zero { false }
		.away_from_zero { true }
		.floor { negative }
		.ceiling { !negative }
	}
}

// round_to rounds to at most `precision` significant digits with the requested
// mode.
pub fn (a Decimal) round_to(precision int, mode RoundingMode) !Decimal {
	if precision < 1 {
		return error('decimal: precision must be positive')
	}
	if a.is_zero() {
		return a
	}
	digits := digit_count(a.coefficient)
	if digits <= precision {
		return a
	}
	drop := digits - precision
	divisor := ten_power(drop)
	quotient, remainder := a.coefficient.abs().div_mod(divisor)
	mut rounded := quotient
	if should_round_up(quotient, remainder, divisor, mode, a.coefficient.signum < 0) {
		rounded = rounded + big.one_int
	}
	if a.coefficient.signum < 0 {
		rounded = rounded.neg()
	}
	return normalize(rounded, checked_exponent(i64(a.exponent) + i64(drop)))
}

// divide returns a / b rounded to the context precision.
pub fn (a Decimal) divide(b Decimal, context Context) !Decimal {
	if b.is_zero() {
		return error('decimal: division by zero')
	}
	if context.precision < 1 {
		return error('decimal: context precision must be positive')
	}
	if a.is_zero() {
		return Decimal.zero()
	}
	sign := a.coefficient.signum * b.coefficient.signum
	mut numerator := a.coefficient.abs()
	mut denominator := b.coefficient.abs()
	mut exponent := i64(a.exponent) - i64(b.exponent)
	digits_a := digit_count(numerator)
	digits_b := digit_count(denominator)
	shift := context.precision + 2 - (digits_a - digits_b)
	if shift > 0 {
		numerator = numerator * ten_power(shift)
		exponent -= i64(shift)
	} else if shift < 0 {
		denominator = denominator * ten_power(-shift)
		exponent -= i64(shift)
	}
	quotient, remainder := numerator.div_mod(denominator)
	mut digits_q := digit_count(quotient)
	drop := digits_q - context.precision
	if drop <= 0 {
		mut coefficient := quotient
		if sign < 0 {
			coefficient = coefficient.neg()
		}
		return normalize(coefficient, checked_exponent(exponent))
	}
	divisor := ten_power(drop)
	truncated, rounding_remainder := quotient.div_mod(divisor)
	mut rounded := truncated
	// The exact discarded fraction is (rounding_remainder + remainder/denominator)
	// / divisor; scale it by divisor*denominator to compare it exactly.
	combined_remainder := rounding_remainder * denominator + remainder
	if should_round_up(rounded, combined_remainder, divisor * denominator,
		context.rounding, sign < 0) {
		rounded = rounded + big.one_int
	}
	exponent += i64(drop)
	mut coefficient := rounded
	if sign < 0 {
		coefficient = coefficient.neg()
	}
	return normalize(coefficient, checked_exponent(exponent))
}

// to_f64 returns the nearest f64 approximation; values outside the f64 range
// become signed infinity.
pub fn (a Decimal) to_f64() f64 {
	mut value := strconv.atof64(a.coefficient.str()) or {
		return if a.coefficient.signum < 0 { -math.inf(1) } else { math.inf(1) }
	}
	if a.exponent > 0 {
		value *= math.pow(10.0, f64(a.exponent))
	} else if a.exponent < 0 {
		value /= math.pow(10.0, f64(-a.exponent))
	}
	return value
}

// to_string renders the value in plain decimal notation.
pub fn (a Decimal) to_string() string {
	if a.exponent == 0 {
		return a.coefficient.str()
	}
	digits := a.coefficient.abs().str()
	negative := a.coefficient.signum < 0
	mut body := ''
	if a.exponent > 0 {
		body = digits + '0'.repeat(a.exponent)
	} else {
		point := digits.len + a.exponent
		if point > 0 {
			body = digits[..point] + '.' + digits[point..]
		} else {
			body = '0.' + '0'.repeat(-point) + digits
		}
	}
	return if negative { '-' + body } else { body }
}

// str renders the value for printing.
pub fn (a Decimal) str() string {
	return a.to_string()
}
