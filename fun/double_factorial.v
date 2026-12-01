module fun

import math

// double_factorial returns the double factorial n!! = n(n-2)(n-4)... down to 1 or 2.
// By convention (-1)!! = 1 and 0!! = 1. Negative n < -1 returns NaN;
// n > 170 overflows f64 and returns NaN.
pub fn double_factorial(n int) f64 {
	if n < -1 || n > 170 {
		return math.nan()
	}
	if n == -1 || n == 0 {
		return 1.0
	}
	mut result := 1.0
	mut k := n
	for k > 1 {
		result *= f64(k)
		if !finite_dfact(result) {
			return math.nan()
		}
		k -= 2
	}
	return result
}

fn finite_dfact(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0)
}
