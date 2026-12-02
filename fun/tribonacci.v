module fun

import math

// tribonacci returns the nth Tribonacci number T_n: T_0=0, T_1=1, T_2=1,
// T_n = T_{n-1} + T_{n-2} + T_{n-3}. Negative n returns NaN.
pub fn tribonacci(n int) f64 {
	if n < 0 {
		return math.nan()
	}
	if n == 0 {
		return 0.0
	}
	if n <= 2 {
		return 1.0
	}
	mut t0 := 0.0
	mut t1 := 1.0
	mut t2 := 1.0
	for k := 3; k <= n; k++ {
		next := t2 + t1 + t0
		t0 = t1
		t1 = t2
		t2 = next
	}
	return t2
}
