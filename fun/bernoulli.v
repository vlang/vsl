module fun

import math

// bernoulli returns the nth Bernoulli number B_n (with B_1 = -1/2).
// Odd indices greater than 1 return 0. n must be non-negative and <= 30;
// out-of-range or negative n returns NaN.
pub fn bernoulli(n int) f64 {
	if n < 0 || n > 30 {
		return math.nan()
	}
	if n % 2 == 1 && n != 1 {
		return 0.0
	}
	return bernoulli_table[n]
}

const bernoulli_table = [
	1.0, // B0
	-0.5, // B1
	1.0 / 6.0, // B2
	0.0, // B3
	-1.0 / 30.0, // B4
	0.0, // B5
	1.0 / 42.0, // B6
	0.0, // B7
	-1.0 / 30.0, // B8
	0.0, // B9
	5.0 / 66.0, // B10
	0.0, // B11
	-691.0 / 2730.0, // B12
	0.0, // B13
	7.0 / 6.0, // B14
	0.0, // B15
	-3617.0 / 510.0, // B16
	0.0, // B17
	43867.0 / 798.0, // B18
	0.0, // B19
	-174611.0 / 330.0, // B20
	0.0, // B21
	854513.0 / 138.0, // B22
	0.0, // B23
	-236364091.0 / 2730.0, // B24
	0.0, // B25
	8553103.0 / 6.0, // B26
	0.0, // B27
	-23749461029.0 / 870.0, // B28
	0.0, // B29
	8615841276005.0 / 14322.0, // B30
]
