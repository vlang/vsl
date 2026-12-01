module fun

import math

// catalan returns the nth Catalan number C_n = binom(2n, n)/(n+1).
// C_0 = 1. Negative n or n > 25 (f64 precision) returns NaN.
pub fn catalan(n int) f64 {
	if n < 0 || n > 25 {
		return math.nan()
	}
	return catalan_binom(2 * n, n) / f64(n + 1)
}

fn catalan_binom(n int, k int) f64 {
	if k < 0 || k > n {
		return 0.0
	}
	k2 := if k > n - k { n - k } else { k }
	mut result := 1.0
	for i := 1; i <= k2; i++ {
		result = result * f64(n - i + 1) / f64(i)
	}
	return result
}
