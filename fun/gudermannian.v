module fun

import math

// gudermannian returns the Gudermannian function gd(x) = 2 atan(tanh(x/2)),
// also equal to asin(tanh x). It maps the real line to (-pi/2, pi/2).
pub fn gudermannian(x f64) f64 {
	if math.is_nan(x) {
		return math.nan()
	}
	if math.is_inf(x, 1) {
		return math.pi / 2.0
	}
	if math.is_inf(x, -1) {
		return -math.pi / 2.0
	}
	return 2.0 * math.atan(math.tanh(x / 2.0))
}

// gudermannian_inv returns the inverse Gudermannian function:
// gd^-1(x) = atanh(sin x) = ln(tan(pi/4 + x/2)). Defined for |x| < pi/2;
// NaN otherwise.
pub fn gudermannian_inv(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || math.abs(x) >= math.pi / 2.0 {
		return math.nan()
	}
	return math.atanh(math.sin(x))
}
