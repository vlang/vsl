module fun

import math

// stirling2 returns the Stirling number of the second kind S(n, k): the number
// of ways to partition n elements into k non-empty subsets. Returns 0 when
// k < 0, k > n, or n < 0; NaN when n is too large for exact f64 computation.
pub fn stirling2(n int, k int) f64 {
	if n < 0 || k < 0 || k > n {
		return 0.0
	}
	if n > 170 {
		return math.nan()
	}
	if k == 0 {
		return if n == 0 { 1.0 } else { 0.0 }
	}
	if k == n {
		return 1.0
	}
	// S(n,k) = k*S(n-1,k) + S(n-1,k-1), keep two rows.
	mut prev := []f64{len: k + 1, init: 0.0}
	prev[0] = 1.0 // S(0,0)
	for i := 1; i <= n; i++ {
		mut cur := []f64{len: k + 1, init: 0.0}
		for j := 1; j <= k && j <= i; j++ {
			cur[j] = f64(j) * prev[j] + prev[j - 1]
		}
		prev = cur.clone()
	}
	return prev[k]
}
