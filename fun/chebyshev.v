module fun

import math

// chebyshev_t returns the Chebyshev polynomial of the first kind T_n(x).
// Recurrence: T_0=1, T_1=x, T_{n+1}=2x T_n - T_{n-1}.
// Negative n or non-finite x returns NaN.
pub fn chebyshev_t(n int, x f64) f64 {
	if n < 0 || math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if n == 0 {
		return 1.0
	}
	mut prev2 := 1.0 // T_0
	mut prev1 := x // T_1
	if n == 1 {
		return prev1
	}
	for k := 1; k < n; k++ {
		next := 2.0 * x * prev1 - prev2
		prev2 = prev1
		prev1 = next
	}
	return prev1
}

// chebyshev_u returns the Chebyshev polynomial of the second kind U_n(x).
// Recurrence: U_0=1, U_1=2x, U_{n+1}=2x U_n - U_{n-1}.
// Negative n or non-finite x returns NaN.
pub fn chebyshev_u(n int, x f64) f64 {
	if n < 0 || math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if n == 0 {
		return 1.0
	}
	mut prev2 := 1.0 // U_0
	mut prev1 := 2.0 * x // U_1
	if n == 1 {
		return prev1
	}
	for k := 1; k < n; k++ {
		next := 2.0 * x * prev1 - prev2
		prev2 = prev1
		prev1 = next
	}
	return prev1
}
