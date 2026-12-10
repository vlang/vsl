module fun

import math

const euler_gamma_ei = 0.5772156649015328606

// ei returns the exponential integral Ei(x) = -PV integral_{-x}^inf exp(-t)/t dt.
// Domain: all finite real x, with Ei(0) = -inf; NaN and infinities return NaN.
// For x < 0 the stable identity Ei(x) = -E1(-x) is used. For 0 < x <= 40 the
// all-positive Maclaurin series is used; for x > 40 an optimally truncated
// asymptotic expansion is used. Both methods are accurate to about 1e-12
// relative across their branch boundaries (the series is closer to machine
// precision). Large positive arguments are evaluated in a scaled form so a
// result that still fits f64 is not lost to an overflowing exp(x).
// Complex arguments and the general En(x) family are not implemented.
pub fn ei(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if x == 0.0 {
		return math.inf(-1)
	}
	if x < 0.0 {
		return -e1(-x)
	}
	if x <= 40.0 {
		return ei_series(x)
	}
	return ei_asymptotic(x)
}

// e1 returns E1(x) = integral_x^inf exp(-t)/t dt for x > 0.
// Domain: x > 0; zero, negative, NaN and infinite inputs return NaN.
// For 0 < x < 8 the convergent alternating series is used (absolute error
// about 5e-15 at x = 8). For 8 <= x < 40 a Lentz continued fraction is used,
// and for x >= 40 an optimally truncated asymptotic expansion is used; both
// retain full double precision immediately across their branch boundaries.
// Complex arguments and the general En(x) family are not implemented.
pub fn e1(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 {
		return math.nan()
	}
	if x < 8.0 {
		return e1_series(x)
	}
	if x < 40.0 {
		return e1_cf(x)
	}
	return e1_asymptotic(x)
}

fn e1_series(x f64) f64 {
	mut sum := -euler_gamma_ei - math.log(x)
	for k := 1; k < 200; k++ {
		term := math.pow(-1.0, f64(k) + 1.0) * math.pow(x, f64(k)) / (f64(k) * math.factorial(f64(k)))
		sum += term
		if math.abs(term) < 1e-16 * math.abs(sum) && k > 5 {
			break
		}
	}
	return sum
}

// e1_cf evaluates E1(x) = exp(-x) / (x+1 - 1/(x+3 - 4/(x+5 - ...))) with
// Lentz's algorithm. The iteration stops once the relative update is at
// machine epsilon, giving an error of a few ulps in the intermediate range.
fn e1_cf(x f64) f64 {
	mut b := x + 1.0
	mut c := 1e300
	mut d := 1.0 / b
	mut h := d
	for i := 1; i < 300; i++ {
		num := -f64(i * i)
		b += 2.0
		d = 1.0 / (num * d + b)
		c = b + num / c
		delta := c * d
		h *= delta
		if math.abs(delta - 1.0) < 1e-16 {
			break
		}
	}
	return h * math.exp(-x)
}

// e1_asymptotic sums E1(x) ~ exp(-x)/x * (1 - 1!/x + 2!/x^2 - ...) through
// the smallest term; this is accurate to a few ulps for x >= 40.
fn e1_asymptotic(x f64) f64 {
	inv := 1.0 / x
	mut sum := 1.0
	mut term := 1.0
	mut sgn := -1.0
	for k := 1; k < 250; k++ {
		next := term * f64(k) * inv
		if next > term {
			break
		}
		term = next
		sum += sgn * term
		sgn = -sgn
		if term < 1e-17 * math.abs(sum) {
			break
		}
	}
	return math.exp(-x) * sum * inv
}

fn ei_series(x f64) f64 {
	mut sum := euler_gamma_ei + math.log(math.abs(x))
	for k := 1; k < 200; k++ {
		term := math.pow(x, f64(k)) / (f64(k) * math.factorial(f64(k)))
		sum += term
		if math.abs(term) < 1e-16 * math.abs(sum) && k > 5 {
			break
		}
	}
	return sum
}

fn ei_asymptotic(x f64) f64 {
	// Ei(x) ~ exp(x)/x * sum_{k>=0} k!/x^k. The divergent series is summed
	// only through its smallest term, which keeps the error near the switch
	// far below the error of a fixed five-term truncation.
	inv := 1.0 / x
	mut sum := 1.0
	mut term := 1.0
	for k := 1; k < 250; k++ {
		next := term * f64(k) * inv
		if next > term {
			break
		}
		term = next
		sum += term
		if term < 1e-17 * sum {
			break
		}
	}
	// root^2 = exp(x) * sum / x. Forming the square root first avoids an
	// overflowing exp(x) when the final Ei result is still representable,
	// while an actually unrepresentable result still becomes +inf.
	root := math.exp(x * 0.5) * math.sqrt(sum * inv)
	return root * root
}
