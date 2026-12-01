module fun

import math

// perrin returns the nth Perrin number P_n: P_0 = 3, P_1 = 0, P_2 = 2,
// P_n = P_{n-2} + P_{n-3}. Negative n returns NaN.
pub fn perrin(n int) f64 {
	if n < 0 {
		return math.nan()
	}
	if n == 0 {
		return 3.0
	}
	if n == 1 {
		return 0.0
	}
	if n == 2 {
		return 2.0
	}
	mut p0 := 3.0 // P_0
	mut p1 := 0.0 // P_1
	mut p2 := 2.0 // P_2
	for k := 3; k <= n; k++ {
		next := p1 + p0
		p0 = p1
		p1 = p2
		p2 = next
	}
	return p2
}
