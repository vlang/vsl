module fun

import math

// laguerre returns the (physicist's) Laguerre polynomial L_n(x).
// Recurrence: L_0=1, L_1=1-x, (n+1)L_{n+1}=(2n+1-x)L_n - n L_{n-1}.
// Negative n or non-finite x returns NaN.
pub fn laguerre(n int, x f64) f64 {
	if n < 0 || math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if n == 0 {
		return 1.0
	}
	if n == 1 {
		return 1.0 - x
	}
	mut prev2 := 1.0 // L_0
	mut prev1 := 1.0 - x // L_1
	for k := 1; k < n; k++ {
		next := (f64(2 * k + 1) - x) * prev1 / f64(k + 1) - f64(k) * prev2 / f64(k + 1)
		prev2 = prev1
		prev1 = next
	}
	return prev1
}
