module fun

import math

// mersenne returns the nth Mersenne number M_n = 2^n - 1.
// n must be non-negative and <= 62 (so the result is exactly representable
// in f64); negative or larger n returns NaN.
pub fn mersenne(n int) f64 {
	if n < 0 || n > 62 {
		return math.nan()
	}
	return math.pow(2.0, f64(n)) - 1.0
}
