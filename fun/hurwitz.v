module fun

import math

// hurwitz_zeta returns the Hurwitz zeta function zeta(s, a) = sum_{n=0}^inf 1/(n+a)^s
// for s > 1 and a > 0. Uses direct summation with an Euler-Maclaurin tail.
// Non-finite input, s <= 1, or a <= 0 returns NaN.
pub fn hurwitz_zeta(s f64, a f64) f64 {
	if math.is_nan(s) || math.is_inf(s, 0) || math.is_nan(a) || math.is_inf(a, 0) || s <= 1.0 || a <= 0.0 {
		return math.nan()
	}
	n := 1000
	mut sum := 0.0
	for k := 0; k < n; k++ {
		sum += 1.0 / math.pow(f64(k) + a, s)
	}
	x := f64(n) + a
	tail := math.pow(x, 1.0 - s) / (s - 1.0) + 0.5 * math.pow(x, -s) +
		(s / 12.0) * math.pow(x, -s - 1.0) -
		(s * (s + 1.0) * (s + 2.0) / 720.0) * math.pow(x, -s - 3.0) +
		(s * (s + 1.0) * (s + 2.0) * (s + 3.0) * (s + 4.0) / 30240.0) *
			math.pow(x, -s - 5.0)
	return sum + tail
}
