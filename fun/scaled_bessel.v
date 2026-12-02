module fun

import math

// bessel_i0e returns I_0(x) * exp(-|x|), which stays finite for large |x|.
// Domain: finite x; NaN or infinity returns NaN.
// For |x| < 15 the unscaled rational approximation is multiplied by exp(-|x|).
// For |x| >= 15 the same asymptotic rational approximation is evaluated with
// its exp(|x|) factor omitted, so neither the unscaled value nor the scaling
// can overflow. Reference tests hold about 1e-13 absolute tolerance near x = 1
// and 2e-6 / 1e-6 absolute tolerance against the I/K large-x asymptotes.
// Non-finite input
// and vectorized/complex variants are intentionally omitted.
pub fn bessel_i0e(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	ax := math.abs(x)
	if ax < 15.0 {
		return bessel_i0(x) * math.exp(-ax)
	}
	z := 1.0 - 15.0 / ax
	return mbpoly(i0pp, 4, z) / (mbpoly(i0qq, 5, z) * math.sqrt(ax))
}

// bessel_i1e returns I_1(x) * exp(-|x|), which stays finite for large |x|.
// Domain: finite x; NaN or infinity returns NaN, and the result keeps the sign
// of x. The method, tolerances and omissions match bessel_i0e; the large-x
// branch evaluates the I_1 asymptotic rational approximation without exp(|x|).
pub fn bessel_i1e(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	ax := math.abs(x)
	if ax < 15.0 {
		return bessel_i1(x) * math.exp(-ax)
	}
	z := 1.0 - 15.0 / ax
	ans := mbpoly(i1pp, 4, z) / (mbpoly(i1qq, 5, z) * math.sqrt(ax))
	if x > 0.0 {
		return ans
	}
	return -ans
}

// bessel_k0e returns K_0(x) * exp(x), which stays finite for large x.
// Domain: x > 0; NaN, infinity, zero and negative x return NaN.
// For x <= 1 the unscaled rational approximation is multiplied by exp(x).
// For x > 1 the asymptotic rational approximation is evaluated without its
// exp(-x) factor, avoiding underflow followed by overflow. Tolerances and
// omissions match bessel_i0e.
pub fn bessel_k0e(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 {
		return math.nan()
	}
	if x <= 1.0 {
		return bessel_k0(x) * math.exp(x)
	}
	z := 1.0 / x
	return mbpoly(k0pp, 7, z) / (mbpoly(k0qq, 7, z) * math.sqrt(x))
}

// bessel_k1e returns K_1(x) * exp(x), which stays finite for large x.
// Domain: x > 0; NaN, infinity, zero and negative x return NaN.
// The method, tolerances and omissions match bessel_k0e; the large-x branch
// evaluates the K_1 asymptotic rational approximation without exp(-x).
pub fn bessel_k1e(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 {
		return math.nan()
	}
	if x <= 1.0 {
		return bessel_k1(x) * math.exp(x)
	}
	z := 1.0 / x
	return mbpoly(k1pp, 7, z) / (mbpoly(k1qq, 7, z) * math.sqrt(x))
}
