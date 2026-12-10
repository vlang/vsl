module fun

import math

// subfactorial returns the number of derangements of n elements, !n.
// !0 = 1, !1 = 0. Negative n or n > 170 (f64 overflow) returns NaN.
pub fn subfactorial(n int) f64 {
	if n < 0 || n > 170 {
		return math.nan()
	}
	if n == 0 {
		return 1.0
	}
	if n == 1 {
		return 0.0
	}
	mut prev2 := 1.0 // !0
	mut prev1 := 0.0 // !1
	for k := 2; k <= n; k++ {
		current := f64(k - 1) * (prev1 + prev2)
		if !finite_subfact(current) {
			return math.nan()
		}
		prev2 = prev1
		prev1 = current
	}
	return prev1
}

fn finite_subfact(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0)
}
