module fun

import math

// lucas returns the nth Lucas number L_n: L_0 = 2, L_1 = 1,
// L_n = L_{n-1} + L_{n-2}. Negative n returns NaN.
pub fn lucas(n int) f64 {
	if n < 0 {
		return math.nan()
	}
	if n == 0 {
		return 2.0
	}
	if n == 1 {
		return 1.0
	}
	mut prev2 := 2.0
	mut prev1 := 1.0
	for k := 2; k <= n; k++ {
		current := prev1 + prev2
		prev2 = prev1
		prev1 = current
	}
	return prev1
}
