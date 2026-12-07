module fun

import math

// padovan returns the nth Padovan number P_n: P_0 = P_1 = P_2 = 1,
// P_n = P_{n-2} + P_{n-3}.
//
// Domain: n >= 0. Negative n returns NaN. Results are computed in f64, so
// large orders lose integer precision and eventually overflow to +Inf; the
// function returns the (possibly infinite) f64 value without error. The
// recurrence stops as soon as an overflow to +Inf is reached.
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
	// Countdown to avoid overflowing the loop counter when n == max_int.
	mut remaining := n - 2
	for remaining > 0 {
		next := p1 + p0
		p0 = p1
		p1 = p2
		p2 = next
		if math.is_inf(p2, 0) {
			return p2
		}
		remaining--
	}
	return p2
}
