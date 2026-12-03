module fun

import math

// probabilists_hermite returns the probabilists' Hermite polynomial He_n(x):
// He_0=1, He_1=x, He_{n+1}=x He_n - n He_{n-1}.
// Negative n or non-finite x returns NaN.
pub fn probabilists_hermite(n int, x f64) f64 {
	if n < 0 || math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if n == 0 {
		return 1.0
	}
	// He_n(0) is exactly 0 for odd n by parity; return early to avoid
	// overflow-induced NaN from the recurrence (e.g. n=303).
	if x == 0.0 && (n % 2) != 0 {
		return 0.0
	}
	mut prev2 := 1.0 // He_0
	mut prev1 := x // He_1
	if n == 1 {
		return prev1
	}
	for k := 1; k < n; k++ {
		next := x * prev1 - f64(k) * prev2
		prev2 = prev1
		prev1 = next
	}
	return prev1
}
