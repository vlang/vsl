module fun

import math

const euler_gamma_ei = 0.5772156649015328606

// ei returns the exponential integral Ei(x).
pub fn ei(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if x == 0.0 {
		return math.inf(-1)
	}
	ax := math.abs(x)
	if ax <= 8.0 {
		return ei_series(x)
	}
	return ei_asymptotic(x)
}

// e1 returns E1(x) = integral_x^inf exp(-t)/t dt for x > 0.
pub fn e1(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 {
		return math.nan()
	}
	if x <= 8.0 {
		return e1_series(x)
	}
	return e1_asymptotic(x)
}

fn e1_series(x f64) f64 {
	mut sum := -euler_gamma_ei - math.log(x)
	for k := 1; k < 200; k++ {
		term := math.pow(-1.0, f64(k) + 1.0) * math.pow(x, f64(k)) / (f64(k) * math.factorial(f64(k)))
		sum += term
		if math.abs(term) < 1e-16 * math.abs(sum) && k > 5 {
			break
		}
	}
	return sum
}

fn e1_asymptotic(x f64) f64 {
	ex := math.exp(-x)
	inv := 1.0 / x
	factor := 1.0 - inv + 2.0 * inv * inv - 6.0 * math.pow(inv, 3.0) + 24.0 * math.pow(inv, 4.0)
	return ex * inv * factor
}

fn ei_series(x f64) f64 {
	mut sum := euler_gamma_ei + math.log(math.abs(x))
	for k := 1; k < 200; k++ {
		term := math.pow(x, f64(k)) / (f64(k) * math.factorial(f64(k)))
		sum += term
		if math.abs(term) < 1e-16 * math.abs(sum) && k > 5 {
			break
		}
	}
	return sum
}

fn ei_asymptotic(x f64) f64 {
	// Ei(x) ~ exp(x)/x * (1 + 1!/x + 2!/x^2 + 3!/x^3 + ...)
	ex := math.exp(x)
	inv := 1.0 / x
	// 1 + 1/x + 2/x^2 + 6/x^3 + 24/x^4
	factor := 1.0 + inv + 2.0 * inv * inv + 6.0 * inv * inv * inv + 24.0 * math.pow(inv, 4.0)
	return ex * inv * factor
}
