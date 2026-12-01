module fun

import math

const euler_gamma_li = 0.5772156649015328606

// li returns the logarithmic integral li(x) = PV integral_0^x dt/ln(t).
// For x > 0 it equals Ei(ln x). li(0) = 0, li(1) = -inf.
pub fn li(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || x < 0.0 {
		return math.nan()
	}
	if x == 0.0 {
		return 0.0
	}
	if x == 1.0 {
		return math.inf(-1)
	}
	l := math.log(x)
	al := math.abs(l)
	if al <= 8.0 {
		return ei_series_li(l)
	}
	return li_asymptotic(x, l)
}

fn ei_series_li(l f64) f64 {
	mut sum := euler_gamma_li + math.log(math.abs(l))
	for k := 1; k < 200; k++ {
		term := math.pow(l, f64(k)) / (f64(k) * math.factorial(f64(k)))
		sum += term
		if math.abs(term) < 1e-16 * math.abs(sum) && k > 5 {
			break
		}
	}
	return sum
}

fn li_asymptotic(x f64, l f64) f64 {
	// li(x) ~ x/ln x * (1 + 1!/ln x + 2!/(ln x)^2 + 3!/(ln x)^3 + ...)
	inv := 1.0 / l
	factor := 1.0 + inv + 2.0 * inv * inv + 6.0 * math.pow(inv, 3.0) + 24.0 * math.pow(inv, 4.0)
	return x * inv * factor
}
