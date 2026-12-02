module fun

import math

// gegenbauer returns the Gegenbauer (ultraspherical) polynomial C_n^lambda(x)
// via the three-term recurrence. n must be non-negative and lambda finite;
// negative n or non-finite lambda/x returns NaN.
pub fn gegenbauer(n int, lambda f64, x f64) f64 {
	if n < 0 || math.is_nan(lambda) || math.is_inf(lambda, 0) || math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if n == 0 {
		return 1.0
	}
	mut prev2 := 1.0 // C_0
	mut prev1 := 2.0 * lambda * x // C_1
	if n == 1 {
		return prev1
	}
	if lambda == 0.0 {
		return 0.0
	}
	for k := 2; k <= n; k++ {
		// C_n = (2(n+lambda-1) x C_{n-1} - (n+2lambda-2) C_{n-2}) / n
		next := (2.0 * (f64(k) + lambda - 1.0) * x * prev1 - (f64(k) + 2.0 * lambda - 2.0) * prev2) / f64(k)
		prev2 = prev1
		prev1 = next
	}
	return prev1
}
