module fun

import math

// pochhammer returns the Pochhammer symbol (rising factorial) (x)_n = x(x+1)...(x+n-1).
// For n == 0 it returns 1. Non-finite x or negative n returns NaN.
pub fn pochhammer(x f64, n int) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || n < 0 {
		return math.nan()
	}
	mut result := 1.0
	for k := 0; k < n; k++ {
		result *= x + f64(k)
		if !finite_poch(result) {
			return math.nan()
		}
	}
	return result
}

fn finite_poch(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0)
}
