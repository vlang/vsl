module fun

import math

// jacobsthal returns the nth Jacobsthal number J_n: J_0 = 0, J_1 = 1,
// J_n = J_{n-1} + 2 J_{n-2}. Negative n returns NaN.
pub fn jacobsthal(n int) f64 {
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
		current := prev1 + 2.0 * prev2
		prev2 = prev1
		prev1 = current
	}
	return prev1
}
