module fun

import math

// relu returns the rectified linear unit: max(0, x).
pub fn relu(x f64) f64 {
	if math.is_nan(x) {
		return math.nan()
	}
	if x < 0.0 {
		return 0.0
	}
	return x
}

// leaky_relu returns max(alpha*x, x) with the given negative slope alpha.
pub fn leaky_relu(x f64, alpha f64) f64 {
	if math.is_nan(x) || math.is_nan(alpha) {
		return math.nan()
	}
	if x < 0.0 {
		return alpha * x
	}
	return x
}

// elu returns the exponential linear unit: x for x>=0 else alpha*(exp(x)-1).
pub fn elu(x f64, alpha f64) f64 {
	if math.is_nan(x) || math.is_nan(alpha) {
		return math.nan()
	}
	if x >= 0.0 {
		return x
	}
	return alpha * (math.exp(x) - 1.0)
}

// softplus returns log(1 + exp(x)), computed stably.
pub fn softplus(x f64) f64 {
	if math.is_nan(x) {
		return math.nan()
	}
	if x > 20.0 {
		return x
	}
	if x < -20.0 {
		return math.exp(x)
	}
	return math.log(1.0 + math.exp(x))
}

// gelu returns the Gaussian error linear unit: 0.5*x*(1+erf(x/sqrt(2))).
pub fn gelu(x f64) f64 {
	if math.is_nan(x) || math.is_inf(x, 0) {
		return math.nan()
	}
	return 0.5 * x * (1.0 + math.erf(x / math.sqrt(2.0)))
}

// silu (swish) returns x * sigmoid(x).
pub fn silu(x f64) f64 {
	if math.is_nan(x) {
		return math.nan()
	}
	return x / (1.0 + math.exp(-x))
}

// mish returns x * tanh(softplus(x)).
pub fn mish(x f64) f64 {
	if math.is_nan(x) {
		return math.nan()
	}
	return x * math.tanh(softplus(x))
}
