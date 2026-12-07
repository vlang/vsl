module fun

import math

// gegenbauer returns the Gegenbauer (ultraspherical) polynomial C_n^lambda(x)
// via the three-term recurrence.
//
// Domain: n >= 0, finite lambda and finite x. Negative n, non-finite lambda or x
// return NaN. lambda == 0 returns 0 for n >= 2 (and C_1 = 0).
//
// Numerical range: the recurrence uses f64 arithmetic, so results lose integer
// precision for large n and overflow to +Inf when the true value exceeds the
// f64 range; intermediate products are divided before multiplication so the
// result is returned whenever it is representable. Intentional omissions:
// complex lambda/x and vectorized evaluation are not supported.
pub fn gegenbauer(n int, lambda f64, x f64) f64 {
	if n < 0 || math.is_nan(lambda) || math.is_inf(lambda, 0) || math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if n == 0 {
		return 1.0
	}
	mut prev2 := 1.0 // C_0
	// C_1 = 2 * lambda * x; compute scaled when doubling lambda would overflow.
	mut prev1 := 2.0 * lambda * x
	if math.is_inf(2.0 * lambda, 0) {
		prev1 = 2.0 * (lambda * x)
	}
	if n == 1 {
		return prev1
	}
	if lambda == 0.0 {
		return 0.0
	}
	for k := 2; k <= n; k++ {
		// C_n = (2(n+lambda-1) x C_{n-1} - (n+2lambda-2) C_{n-2}) / n
		// Divide coefficients by k before multiplying to avoid intermediate overflow.
		next := (2.0 * (f64(k) + lambda - 1.0) / f64(k)) * x * prev1 - ((f64(k - 2) + 2.0 * lambda) / f64(k)) * prev2
		prev2 = prev1
		prev1 = next
	}
	return prev1
}
