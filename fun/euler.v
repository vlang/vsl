module fun

import math

// euler_number returns the nth Euler (secant) number E_n, with E_0=1, E_2=-1,
// E_4=5, E_6=-61, ... Odd indices are zero. n must be even and <= 20;
// negative, odd, or out-of-range n returns NaN.
pub fn euler_number(n int) f64 {
	if n < 0 || n > 20 || n % 2 == 1 {
		return math.nan()
	}
	return euler_table[n / 2]
}

const euler_table = [
	1.0, // E0
	-1.0, // E2
	5.0, // E4
	-61.0, // E6
	1385.0, // E8
	-50521.0, // E10
	2702765.0, // E12
	-199360981.0, // E14
	19391512145.0, // E16
	-2404879675441.0, // E18
	370371188237525.0, // E20
]
