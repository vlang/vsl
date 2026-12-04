module fun

import math

// factorial_int returns n! as f64 for small n.
fn factorial_int(n int) f64 {
	if n < 0 {
		return math.nan()
	}
	mut r := 1.0
	for i := 2; i <= n; i++ {
		r *= f64(i)
	}
	return r
}

// polygamma returns the polygamma function of order n: psi_n(x) = d^(n+1) log Gamma(x) / dx^(n+1).
// n must be >= 0. For n == 0 it delegates to digamma. For n >= 1, x must be positive and
// finite; non-positive or non-finite x returns NaN.
pub fn polygamma(n int, x f64) f64 {
	if n < 0 || math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if n == 0 {
		return digamma(x)
	}
	if x <= 0.0 {
		return math.nan()
	}
	// Shift small x up to a comfortable region using the recurrence, tracking the correction.
	mut xx := x
	mut correction := 0.0
	sign := if (n + 1) % 2 == 0 { 1.0 } else { -1.0 }
	fact := factorial_int(n)
	for xx < 10.0 {
		correction += sign * fact * math.pow(xx, -f64(n + 1))
		xx += 1.0
	}
	// Series with M terms + Euler-Maclaurin tail.
	m := 100
	mut sum := 0.0
	for k := 0; k < m; k++ {
		sum += 1.0 / math.pow(xx + f64(k), f64(n + 1))
	}
	p := f64(n + 1)
	tt := xx + f64(m)
	tail := 1.0 / ((p - 1.0) * math.pow(tt, p - 1.0)) + 0.5 / math.pow(tt, p) +
		p / (12.0 * math.pow(tt, p + 1.0)) -
		p * (p + 1.0) * (p + 2.0) / (720.0 * math.pow(tt, p + 3.0))
	sum += tail
	return sign * fact * sum + correction
}

// trigamma is a convenience wrapper for polygamma(1, x).
pub fn trigamma(x f64) f64 {
	return polygamma(1, x)
}
