module fun

import math

// legendre returns the Legendre polynomial P_n(x) evaluated at x using the
// standard three-term recurrence, with coefficients divided by k+1 before
// multiplication so intermediate terms do not overflow ahead of the result.
// Domain: n >= 0 and finite real x; negative n, NaN, and infinities return
// NaN. Values for moderate n and |x| <= 1 agree with references to about
// 1e-14; large finite x can still overflow when P_n itself exceeds the f64
// range. Complex arguments and associated Legendre functions are not supported.
pub fn legendre(n int, x f64) f64 {
	if n < 0 || math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if n == 0 {
		return 1.0
	}
	if n == 1 {
		return x
	}
	mut prev2 := 1.0 // P_0
	mut prev1 := x // P_1
	for k := 1; k < n; k++ {
		// P_{k+1} = ((2k+1)/(k+1))*x*P_k - (k/(k+1))*P_{k-1}
		next := (f64(2 * k + 1) / f64(k + 1)) * x * prev1 - (f64(k) / f64(k + 1)) * prev2
		prev2 = prev1
		prev1 = next
	}
	return prev1
}
