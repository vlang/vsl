module fun

import math

// dawson returns Dawson's integral F(x) = exp(-x^2) * integral_0^x exp(t^2) dt.
// The function is odd: dawson(-x) = -dawson(x); NaN and infinite inputs return NaN.
//
// Domain and accuracy:
//   - |x| <= 5 uses the positive-term Maclaurin series of the integral,
//     scaled by exp(-x^2) at the end, so there is no cancellation between
//     terms; absolute error is at the rounding level (below 1e-15).
//   - |x| > 5 uses the asymptotic expansion F(x) ~ 1/(2x) * sum_k
//     (2k-1)!!/(2x^2)^k, truncated at its smallest term. The relative error
//     is below 1e-10 immediately above the boundary and approaches machine
//     precision as |x| grows.
//
// See fun/README.md for the supporting reference-value tests.
pub fn dawson(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	if x == 0.0 {
		return 0.0
	}
	sign := if x < 0.0 { -1.0 } else { 1.0 }
	ax := math.abs(x)
	if ax <= 5.0 {
		return sign * dawson_series(ax)
	}
	return sign * dawson_asymptotic(ax)
}

fn dawson_series(x f64) f64 {
	// F(x) = exp(-x^2) * integral_0^x exp(t^2) dt, and the integral's
	// Maclaurin series sum_n x^(2n+1)/(n!(2n+1)) has only positive terms.
	// Summing it and scaling once at the end avoids the cancellation of the
	// alternating form, which limited absolute accuracy to a few 1e-6 near
	// |x| = 5.
	mut sum := x // n=0
	mut term := x
	for n := 1; n < 300; n++ {
		// term_n = term_{n-1} * x^2 (2n-1) / (n (2n+1))
		term *= x * x * (2.0 * f64(n) - 1.0) / (f64(n) * (2.0 * f64(n) + 1.0))
		sum += term
		if term < 1e-17 * sum {
			break
		}
	}
	return math.exp(-x * x) * sum
}

fn dawson_asymptotic(x f64) f64 {
	// F(x) ~ 1/(2x) * (1 + 1/(2x^2) + 3/(2x^2)^2 + 15/(2x^2)^3 + ...)
	// with u = 1/(2x^2). Sum through the smallest term; truncating at a fixed
	// number of terms loses accuracy just above the |x| = 5 branch boundary.
	inv := 1.0 / (2.0 * x)
	u := 2.0 * inv * inv
	mut sum := 1.0
	mut term := 1.0
	for k := 1; k < 400; k++ {
		next := term * f64(2 * k - 1) * u
		if next > term {
			break
		}
		term = next
		sum += term
		if term < 1e-17 * sum {
			break
		}
	}
	return inv * sum
}
