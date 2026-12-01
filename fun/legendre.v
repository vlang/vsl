module fun

import math

// legendre returns the Legendre polynomial P_n(x) evaluated at x.
// Uses the standard three-term recurrence. n must be non-negative;
// negative n returns NaN. x may be any finite real.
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
		// P_{k+1} = ((2k+1)*x*P_k - k*P_{k-1})/(k+1)
		next := (f64(2 * k + 1) * x * prev1 - f64(k) * prev2) / f64(k + 1)
		prev2 = prev1
		prev1 = next
	}
	return prev1
}
