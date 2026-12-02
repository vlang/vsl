module fun

import math

// jacobsthal_lucas returns the nth Jacobsthal-Lucas number j_n: j_0 = 2,
// j_1 = 1, j_n = j_{n-1} + 2 j_{n-2}. Negative n returns NaN.
pub fn jacobsthal_lucas(n int) f64 {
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
		current := prev1 + 2.0 * prev2
		prev2 = prev1
		prev1 = current
	}
	return prev1
}
