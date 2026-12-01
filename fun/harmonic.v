module fun

import math

// harmonic returns the nth harmonic number H_n = sum_{k=1}^n 1/k.
// H_0 = 0. Negative n returns NaN.
pub fn harmonic(n int) f64 {
	if n < 0 {
		return math.nan()
	}
	mut sum := 0.0
	for k := 1; k <= n; k++ {
		sum += 1.0 / f64(k)
	}
	return sum
}

// generalized_harmonic returns the generalized harmonic number
// H_n^(m) = sum_{k=1}^n 1/k^m for m >= 1. H_0^(m) = 0.
// Negative n or m < 1 returns NaN.
pub fn generalized_harmonic(n int, m int) f64 {
	if n < 0 || m < 1 {
		return math.nan()
	}
	mut sum := 0.0
	for k := 1; k <= n; k++ {
		sum += 1.0 / math.pow(f64(k), f64(m))
	}
	return sum
}
