module fun

import math

// stirling1 returns the signed Stirling number of the first kind s(n,k):
// the coefficient of x^k in the falling factorial x(x-1)...(x-n+1).
// Returns 0 when k < 0, k > n, or n < 0; NaN when n > 170.
pub fn stirling1(n int, k int) f64 {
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
	// s(n,k) = s(n-1,k-1) - (n-1) s(n-1,k)
	mut prev := []f64{len: k + 1, init: 0.0}
	prev[0] = 1.0 // s(0,0)
	for i := 1; i <= n; i++ {
		mut cur := []f64{len: k + 1, init: 0.0}
		for j := 1; j <= k && j <= i; j++ {
			cur[j] = prev[j - 1] - f64(i - 1) * prev[j]
		}
		prev = cur.clone()
	}
	return prev[k]
}
