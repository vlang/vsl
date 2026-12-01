module fun

import math

// motzkin returns the nth Motzkin number M_n. M_0 = 1, M_1 = 1.
// Negative n or n > 25 (f64 precision) returns NaN.
pub fn motzkin(n int) f64 {
	if n < 0 || n > 25 {
		return math.nan()
	}
	mut m := []f64{len: n + 1, init: 0.0}
	m[0] = 1.0
	if n == 0 {
		return m[0]
	}
	m[1] = 1.0
	for i := 1; i < n; i++ {
		mut sum := m[i]
		for k := 0; k <= i - 1; k++ {
			sum += m[k] * m[i - 1 - k]
		}
		m[i + 1] = sum
	}
	return m[n]
}
