module fun

import math

// bessel_i0e returns the exponentially scaled modified Bessel I_0:
// I_0(x) * exp(-|x|), which stays finite for large |x|.
pub fn bessel_i0e(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	return bessel_i0(x) * math.exp(-math.abs(x))
}

// bessel_i1e returns the exponentially scaled modified Bessel I_1:
// I_1(x) * exp(-|x|), which stays finite for large |x|.
pub fn bessel_i1e(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	return bessel_i1(x) * math.exp(-math.abs(x))
}

// bessel_k0e returns the exponentially scaled modified Bessel K_0:
// K_0(x) * exp(x), for x > 0.
pub fn bessel_k0e(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 {
		return math.nan()
	}
	return bessel_k0(x) * math.exp(x)
}

// bessel_k1e returns the exponentially scaled modified Bessel K_1:
// K_1(x) * exp(x), for x > 0.
pub fn bessel_k1e(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 {
		return math.nan()
	}
	return bessel_k1(x) * math.exp(x)
}
