module fun

import math

// hermite returns the physicist's Hermite polynomial H_n(x).
// Recurrence: H_0=1, H_1=2x, H_{n+1}=2x H_n - 2n H_{n-1}.
// Negative n or non-finite x returns NaN.
pub fn hermite(n int, x f64) f64 {
	if n < 0 || math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if n == 0 {
		return 1.0
	}
	mut prev2 := 1.0 // H_0
	mut prev1 := 2.0 * x // H_1
	if n == 1 {
		return prev1
	}
	for k := 1; k < n; k++ {
		next := 2.0 * x * prev1 - 2.0 * f64(k) * prev2
		prev2 = prev1
		prev1 = next
	}
	return prev1
}
