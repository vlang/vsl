module fun

import math

// bell_number returns the nth Bell number B_n (number of set partitions of n elements).
// B_0 = 1. Negative n or n > 25 (f64 precision/overflow) returns NaN.
pub fn bell_number(n int) f64 {
	if n < 0 || n > 25 {
		return math.nan()
	}
	mut bells := []f64{len: n + 1, init: 0.0}
	bells[0] = 1.0
	for m := 0; m < n; m++ {
		mut sum := 0.0
		for k := 0; k <= m; k++ {
			sum += bell_binom(m, k) * bells[k]
		}
		bells[m + 1] = sum
	}
	return bells[n]
}

fn bell_binom(n int, k int) f64 {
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
