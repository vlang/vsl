module fun

import math

fn fractional_bessel_check(order f64, x f64, name string) ! {
	if math.is_nan(order) || math.is_inf(order, 0) || order < 0.0 {
		return error('${name}: order must be finite and non-negative')
	}
	if math.is_nan(x) || math.is_inf(x, 0) || x < 0.0 {
		return error('${name}: argument must be finite and non-negative')
	}
}

fn fractional_bessel_series(order f64, x f64, sign_flips bool) f64 {
	if x == 0.0 {
		if order == 0.0 {
			return 1.0
		}
		return 0.0
	}
	half_log := math.log(x / 2.0)
	mut result := 0.0
	for k in 0 .. 500 {
		log_gamma_value, gamma_sign := log_gamma_sign(order + f64(k) + 1.0)
		log_term := f64(2 * k) * half_log + order * half_log -
			log_gamma(f64(k + 1)) - log_gamma_value
		mut term := math.exp(log_term)
		if gamma_sign < 0 {
			term = -term
		}
		if sign_flips && k % 2 == 1 {
			result -= term
		} else {
			result += term
		}
		if math.abs(term) < 1e-17 * math.abs(result) {
			break
		}
		if !finite_bessel(result) {
			return math.inf(1)
		}
	}
	return result
}

fn asymptotic_jv(order f64, x f64) f64 {
	chi := x - order * math.pi / 2.0 - math.pi / 4.0
	even, odd := hankel_series(order, x)
	return math.sqrt(2.0 / (math.pi * x)) * (math.cos(chi) * even - math.sin(chi) * odd)
}

fn hankel_series(order f64, x f64) (f64, f64) {
	mut coefficient := 1.0
	mut even := 1.0
	mut odd := 0.0
	for k in 1 .. 200 {
		coefficient *= (4.0 * order * order - f64(2 * k - 1) * f64(2 * k - 1)) /
			(8.0 * f64(k) * x)
		// Hankel's expansion alternates once per pair of coefficients; without
		// this sign the series converges to the wrong value even for x >> order.
		term := if (k / 2) % 2 == 1 { -coefficient } else { coefficient }
		if k % 2 == 0 {
			even += term
		} else {
			odd += term
		}
		if math.abs(coefficient) < 1e-18 {
			break
		}
	}
	return even, odd
}

fn asymptotic_yv(order f64, x f64) f64 {
	chi := x - order * math.pi / 2.0 - math.pi / 4.0
	even, odd := hankel_series(order, x)
	return math.sqrt(2.0 / (math.pi * x)) * (math.sin(chi) * even + math.cos(chi) * odd)
}

fn finite_bessel(value f64) bool {
	return !math.is_nan(value) && !math.is_inf(value, 0)
}

// jv_downward evaluates J_order(x) by Miller's downward recurrence. The series
// is used only to seed two high-order values, where its terms are monotone and
// free of cancellation; the recurrence then descends in the stable direction.
fn jv_downward(order f64, x f64) !f64 {
	mut start := int(math.abs(order)) + int(x) + 30
	if start < 30 {
		start = 30
	}
	mut high := fractional_bessel_series(order + f64(start), x, true)
	mut next := fractional_bessel_series(order + f64(start + 1), x, true)
	if !finite_bessel(high) || !finite_bessel(next) {
		return error('fun.bessel_jv: recurrence seed is not finite')
	}
	for k := start; k >= 1; k-- {
		low := 2.0 * (order + f64(k)) / x * high - next
		next = high
		high = low
	}
	if !finite_bessel(high) {
		return error('fun.bessel_jv: result is not finite')
	}
	return high
}

// bessel_jv returns the cylindrical Bessel function of the first kind with
// real non-negative order `order` at non-negative argument `x`. The power
// series is used for small x, a downward recurrence for moderate x or large
// orders, and Hankel's asymptotic expansion only when x exceeds both 25 and
// order² + 10, where that expansion actually converges. Non-finite results are
// reported as errors. Negative orders and arguments are rejected.
pub fn bessel_jv(order f64, x f64) !f64 {
	fractional_bessel_check(order, x, 'fun.bessel_jv') or {
		return err
	}
	if x == 0.0 {
		return if order == 0.0 { 1.0 } else { 0.0 }
	}
	mut value := 0.0
	if x < 15.0 {
		value = fractional_bessel_series(order, x, true)
	} else if x > math.max(25.0, order * order + 10.0) {
		value = asymptotic_jv(order, x)
	} else {
		return jv_downward(order, x)
	}
	if !finite_bessel(value) {
		return error('fun.bessel_jv: result is not finite')
	}
	return value
}

// bessel_iv returns the modified Bessel function of the first kind with real
// non-negative order at a non-negative argument. The all-positive series is
// numerically stable but can overflow for very large arguments, which is
// documented rather than silently clamped.
pub fn bessel_iv(order f64, x f64) !f64 {
	fractional_bessel_check(order, x, 'fun.bessel_iv') or {
		return err
	}
	value := fractional_bessel_series(order, x, false)
	if !finite_bessel(value) {
		return error('fun.bessel_iv: result is not finite')
	}
	return value
}

// jv_negative_order evaluates J_{-order}(x) for order >= 0. The power series
// handles small arguments, while the downward recurrence is stable for J in
// the moderate-argument range.
fn jv_negative_order(order f64, x f64) !f64 {
	mut value := 0.0
	if x < 15.0 {
		value = fractional_bessel_series(-order, x, true)
	} else {
		value = jv_downward(-order, x)!
	}
	if !finite_bessel(value) {
		return error('fun.bessel_yv: companion J is not finite')
	}
	return value
}

// near_integer_order reports whether order is within 1e-4 of an integer, where
// the reflection formulas lose too many digits to cancellation.
fn near_integer_order(order f64) bool {
	return math.abs(math.sin(math.pi * order)) < 1e-4
}

// bessel_yv returns the cylindrical Bessel function of the second kind with
// real non-negative order at positive argument `x`. It uses the reflection
// formula Y_order = (cos(order*pi) J_order - J_-order) / sin(order*pi) for
// small and moderate arguments and Hankel's asymptotic expansion for large x.
//
// Orders within 1e-4 of an integer are rejected because the reflection formula
// loses too many digits there; use bessel_yn for integer orders. The argument
// must be positive and finite, and non-finite results are reported as errors.
pub fn bessel_yv(order f64, x f64) !f64 {
	fractional_bessel_check(order, x, 'fun.bessel_yv') or {
		return err
	}
	if x == 0.0 {
		return error('fun.bessel_yv: argument must be positive')
	}
	if near_integer_order(order) {
		return error('fun.bessel_yv: order is too close to an integer; use fun.bessel_yn')
	}
	mut value := 0.0
	if x > math.max(25.0, order * order + 10.0) {
		value = asymptotic_yv(order, x)
	} else {
		jv := bessel_jv(order, x)!
		j_neg := jv_negative_order(order, x)!
		value = (math.cos(math.pi * order) * jv - j_neg) / math.sin(math.pi * order)
	}
	if !finite_bessel(value) {
		return error('fun.bessel_yv: result is not finite')
	}
	return value
}

// asymptotic_kv evaluates K_order(x) for large x from its descending
// asymptotic series in inverse powers of x.
fn asymptotic_kv(order f64, x f64) f64 {
	mut sum := 1.0
	mut term := 1.0
	for k in 1 .. 100 {
		previous := math.abs(term)
		term *= (4.0 * order * order - f64(2 * k - 1) * f64(2 * k - 1)) / (8.0 * f64(k) * x)
		sum += term
		if math.abs(term) < 1e-18 || math.abs(term) > previous {
			break
		}
	}
	return math.sqrt(math.pi / (2.0 * x)) * math.exp(-x) * sum
}

// bessel_kv returns the modified cylindrical Bessel function of the second
// kind with real non-negative order at positive argument `x`. Moderate
// arguments use the reflection formula
// K_order = pi/2 (I_-order - I_order) / sin(order*pi); large arguments use the
// descending asymptotic series, where the reflection formula would cancel.
//
// Orders within 1e-4 of an integer are rejected; use bessel_kn for integer
// orders. The argument must be positive and finite, and non-finite results are
// reported as errors.
pub fn bessel_kv(order f64, x f64) !f64 {
	fractional_bessel_check(order, x, 'fun.bessel_kv') or {
		return err
	}
	if x == 0.0 {
		return error('fun.bessel_kv: argument must be positive')
	}
	if near_integer_order(order) {
		return error('fun.bessel_kv: order is too close to an integer; use fun.bessel_kn')
	}
	mut value := 0.0
	if x >= 20.0 {
		value = asymptotic_kv(order, x)
	} else {
		iv := bessel_iv(order, x)!
		i_neg := fractional_bessel_series(-order, x, false)
		value = (math.pi / 2.0) * (i_neg - iv) / math.sin(math.pi * order)
	}
	if !finite_bessel(value) {
		return error('fun.bessel_kv: result is not finite')
	}
	return value
}
