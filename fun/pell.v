module fun

import math

// pell returns the nth Pell number P_n: P_0 = 0, P_1 = 1,
// P_n = 2 P_{n-1} + P_{n-2}. Negative n returns NaN.
pub fn pell(n int) f64 {
	if n < 0 {
		return math.nan()
	}
	if n == 0 {
		return 0.0
	}
	if n == 1 {
		return 1.0
	}
	mut prev2 := 0.0
	mut prev1 := 1.0
	for k := 2; k <= n; k++ {
		current := 2.0 * prev1 + prev2
		prev2 = prev1
		prev1 = current
	}
	return prev1
}
