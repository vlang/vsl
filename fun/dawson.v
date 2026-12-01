module fun

import math

// dawson returns Dawson's integral F(x) = exp(-x^2) * integral_0^x exp(t^2) dt.
// Series for |x| <= 5, asymptotic expansion for larger |x|. Odd function.
pub fn dawson(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if x == 0.0 {
		return 0.0
	}
	sign := if x < 0.0 { -1.0 } else { 1.0 }
	ax := math.abs(x)
	if ax <= 5.0 {
		return sign * dawson_series(ax)
	}
	return sign * dawson_asymptotic(ax)
}

fn dawson_series(x f64) f64 {
	// F(x) = sum_{n=0}^\infty (-1)^n 2^n x^(2n+1) / (1*3*...*(2n+1))
	mut sum := x // n=0
	mut term := x
	for n := 1; n < 300; n++ {
		// term_n = term_{n-1} * (-2 x^2) / (2n+1)
		term *= -2.0 * x * x / f64(2 * n + 1)
		sum += term
		if math.abs(term) < 1e-16 * math.abs(sum) && n > 5 {
			break
		}
	}
	return sum
}

fn dawson_asymptotic(x f64) f64 {
	// F(x) ~ 1/(2x) + 1/(4x^3) + 3/(8x^5) + 15/(16x^7) + ...
	inv := 1.0 / (2.0 * x)
	u := inv * inv
	return inv * (1.0 + u + 3.0 * u * u + 15.0 * u * u * u + 105.0 * u * u * u * u)
}
