module fun

import math

// pell_lucas returns the nth Pell-Lucas number Q_n: Q_0 = 2, Q_1 = 2,
// Q_n = 2 Q_{n-1} + Q_{n-2}. Negative n returns NaN.
pub fn pell_lucas(n int) f64 {
	if n < 0 {
		return math.nan()
	}
	if n == 0 || n == 1 {
		return 2.0
	}
	mut prev2 := 2.0
	mut prev1 := 2.0
	for k := 2; k <= n; k++ {
		current := 2.0 * prev1 + prev2
		prev2 = prev1
		prev1 = current
	}
	return prev1
}
