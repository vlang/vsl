module fun

import math

const euler_gamma_shi = 0.5772156649015328606

// shi returns the hyperbolic sine integral Shi(x) = integral_0^x sinh(t)/t dt.
pub fn shi(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if x == 0.0 {
		return 0.0
	}
	sign := if x < 0.0 { -1.0 } else { 1.0 }
	ax := math.abs(x)
	if ax <= 8.0 {
		return sign * shi_series(ax)
	}
	return sign * shi_asymptotic(ax)
}

// chi returns the hyperbolic cosine integral Chi(x) for x>0.
// Chi(0) = -inf.
pub fn chi(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 {
		return math.nan()
	}
	if x <= 8.0 {
		return chi_series(x)
	}
	return chi_asymptotic(x)
}

fn shi_series(x f64) f64 {
	// Shi(x) = sum_{k=0}^\infty x^(2k+1) / ((2k+1)(2k+1)!)
	mut sum := 0.0
	mut term := x // k=0
	for k := 0; k < 300; k++ {
		sum += term
		// a_{k+1} / a_k = x^2 (2k+1) / ((2k+2) (2k+3)^2)
		term *= x * x * f64(2 * k + 1) / (f64(2 * k + 2) * f64(2 * k + 3) * f64(2 * k + 3))
		if math.abs(term) < 1e-16 * math.abs(sum) && k > 5 {
			break
		}
	}
	return sum
}

fn chi_series(x f64) f64 {
	// Chi(x) = gamma + ln x + sum_{k=1}^\infty x^(2k)/(2k*(2k)!)
	mut sum := euler_gamma_shi + math.log(x)
	for k := 1; k < 300; k++ {
		term := math.pow(x, f64(2 * k)) / (f64(2 * k) * math.factorial(f64(2 * k)))
		sum += term
		if math.abs(term) < 1e-16 * math.abs(sum) && k > 5 {
			break
		}
	}
	return sum
}

fn shi_asymptotic(x f64) f64 {
	ex := math.exp(x)
	inv := 1.0 / x
	factor := 1.0 + inv + 2.0 * inv * inv + 6.0 * math.pow(inv, 3.0) + 24.0 * math.pow(inv, 4.0)
	return 0.5 * ex * inv * factor
}

fn chi_asymptotic(x f64) f64 {
	ex := math.exp(x)
	inv := 1.0 / x
	factor := 1.0 + inv + 2.0 * inv * inv + 6.0 * math.pow(inv, 3.0) + 24.0 * math.pow(inv, 4.0)
	return 0.5 * ex * inv * factor
}
