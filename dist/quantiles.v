module dist

import math

fn check_probability(p f64) bool {
	return !math.is_nan(p) && p > 0.0 && p < 1.0
}

// uniform_quantile returns the p-quantile of U(a, b).
pub fn uniform_quantile(p f64, a f64, b f64) !f64 {
	if !check_probability(p) || math.is_nan(a) || math.is_inf(a, 0) || math.is_nan(b)
		|| math.is_inf(b, 0) || a >= b {
		return error('dist.uniform_quantile: require 0<p<1 and finite a<b')
	}
	return a + p * (b - a)
}

// exponential_quantile returns the p-quantile of Exp(rate).
pub fn exponential_quantile(p f64, rate f64) !f64 {
	if !check_probability(p) || math.is_nan(rate) || math.is_inf(rate, 0) || rate <= 0.0 {
		return error('dist.exponential_quantile: require 0<p<1 and positive finite rate')
	}
	return -math.log(1.0 - p) / rate
}

// cauchy_quantile returns the p-quantile of Cauchy(x0, scale).
pub fn cauchy_quantile(p f64, x0 f64, scale f64) !f64 {
	if !check_probability(p) || math.is_nan(x0) || math.is_inf(x0, 0) || math.is_nan(scale)
		|| math.is_inf(scale, 0) || scale <= 0.0 {
		return error('dist.cauchy_quantile: require 0<p<1 and positive finite scale')
	}
	return x0 + scale * math.tan(math.pi * (p - 0.5))
}

// logistic_quantile returns the p-quantile of Logistic(mu, scale).
pub fn logistic_quantile(p f64, mu f64, scale f64) !f64 {
	if !check_probability(p) || math.is_nan(mu) || math.is_inf(mu, 0) || math.is_nan(scale)
		|| math.is_inf(scale, 0) || scale <= 0.0 {
		return error('dist.logistic_quantile: require 0<p<1 and positive finite scale')
	}
	return mu + scale * math.log(p / (1.0 - p))
}

// laplace_quantile returns the p-quantile of Laplace(mu, scale).
pub fn laplace_quantile(p f64, mu f64, scale f64) !f64 {
	if !check_probability(p) || math.is_nan(mu) || math.is_inf(mu, 0) || math.is_nan(scale)
		|| math.is_inf(scale, 0) || scale <= 0.0 {
		return error('dist.laplace_quantile: require 0<p<1 and positive finite scale')
	}
	centered := p - 0.5
	sign := if centered < 0.0 { -1.0 } else { 1.0 }
	return mu - sign * scale * math.log(1.0 - 2.0 * math.abs(centered))
}
