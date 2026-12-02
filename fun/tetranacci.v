module fun

import math

// tetranacci returns the nth Tetranacci number: T_0=T_1=T_2=0, T_3=1,
// T_n = T_{n-1} + T_{n-2} + T_{n-3} + T_{n-4}. Negative n returns NaN.
pub fn tetranacci(n int) f64 {
	if n < 0 {
		return math.nan()
	}
	if n <= 2 {
		return 0.0
	}
	if n == 3 {
		return 1.0
	}
	mut t0 := 0.0
	mut t1 := 0.0
	mut t2 := 0.0
	mut t3 := 1.0
	for k := 4; k <= n; k++ {
		next := t3 + t2 + t1 + t0
		t0 = t1
		t1 = t2
		t2 = t3
		t3 = next
	}
	return t3
}
