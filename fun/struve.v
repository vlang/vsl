module fun

import math

// struve returns the Struve function H_n(x) for n = 0 or 1.
// Uses the power series. Non-finite x, |x| > 30, or n outside {0,1} returns NaN.
pub fn struve(n int, x f64) f64 {
	if n < 0 || n > 1 || math.is_nan(x) || math.is_inf(x, 0) || math.abs(x) > 30.0 {
		return math.nan()
	}
	mut sum := 0.0
	half := x / 2.0
	for k := 0; k < 200; k++ {
		num := math.pow(half, f64(2 * k + n + 1))
		den := math.gamma(f64(k) + 1.5) * math.gamma(f64(k) + f64(n) + 1.5)
		term := math.pow(-1.0, f64(k)) * num / den
		sum += term
		if math.abs(term) < 1e-16 * math.abs(sum) && k > 10 {
			break
		}
	}
	return sum
}
