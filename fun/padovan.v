module fun

import math

// padovan returns the nth Padovan number P_n: P_0 = P_1 = P_2 = 1,
// P_n = P_{n-2} + P_{n-3}. Negative n returns NaN.
pub fn padovan(n int) f64 {
	if n < 0 {
		return math.nan()
	}
	if n <= 2 {
		return 1.0
	}
	mut p0 := 1.0 // P_0
	mut p1 := 1.0 // P_1
	mut p2 := 1.0 // P_2
	for k := 3; k <= n; k++ {
		next := p1 + p0
		p0 = p1
		p1 = p2
		p2 = next
	}
	return p2
}
