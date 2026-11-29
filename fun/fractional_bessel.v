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
		log_term := f64(2 * k) * half_log + order * half_log -
			log_gamma(f64(k + 1)) - log_gamma(order + f64(k + 1))
		term := math.exp(log_term)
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
	mut coefficient := 1.0
	mut even := 1.0
	mut odd := 0.0
	for k in 1 .. 40 {
		coefficient *= (4.0 * order * order - f64(2 * k - 1) * f64(2 * k - 1)) /
			(8.0 * f64(k) * x)
		if k % 2 == 0 {
			even += coefficient
		} else {
			odd += coefficient
		}
		if math.abs(coefficient) < 1e-16 {
			break
		}
	}
	return math.sqrt(2.0 / (math.pi * x)) * (math.cos(chi) * even - math.sin(chi) * odd)
}

fn finite_bessel(value f64) bool {
	return !math.is_nan(value) && !math.is_inf(value, 0)
}

// bessel_jv returns the cylindrical Bessel function of the first kind with
// real non-negative order `order` at non-negative argument `x`. It uses the
// power series for x < 25 and a large-argument asymptotic expansion beyond.
// Negative orders and arguments are rejected; Y_v and K_v remain out of scope.
pub fn bessel_jv(order f64, x f64) !f64 {
	fractional_bessel_check(order, x, 'fun.bessel_jv') or {
		return err
	}
	if x == 0.0 {
		return if order == 0.0 { 1.0 } else { 0.0 }
	}
	if x < 25.0 {
		return fractional_bessel_series(order, x, true)
	}
	return asymptotic_jv(order, x)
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
