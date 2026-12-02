module dist

import math
import vsl.fun

fn gamma_beta_finite_positive(value f64) bool {
	return !math.is_nan(value) && !math.is_inf(value, 0) && value > 0.0
}

// gamma_pdf returns the Gamma(shape, scale) density at x (x >= 0).
pub fn gamma_pdf(x f64, shape f64, scale f64) !f64 {
	if !gamma_beta_finite_positive(shape) || !gamma_beta_finite_positive(scale) || math.is_nan(x) || math.is_inf(x, 0) || x < 0.0 {
		return error('dist.gamma_pdf: require finite x>=0 and positive shape/scale')
	}
	if x == 0.0 {
		return if shape == 1.0 { 1.0 / scale } else { 0.0 }
	}
	log_density := (shape - 1.0) * math.log(x) - x / scale - math.log_gamma(shape) - shape * math.log(scale)
	return math.exp(log_density)
}

// gamma_cdf returns the Gamma(shape, scale) cumulative probability at x.
pub fn gamma_cdf(x f64, shape f64, scale f64) !f64 {
	if !gamma_beta_finite_positive(shape) || !gamma_beta_finite_positive(scale) || math.is_nan(x) || math.is_inf(x, 0) || x < 0.0 {
		return error('dist.gamma_cdf: require finite x>=0 and positive shape/scale')
	}
	if x == 0.0 {
		return 0.0
	}
	return fun.gammainc(shape, x / scale) or { return err }
}

// beta_pdf returns the Beta(a, b) density at x in (0, 1).
pub fn beta_pdf(x f64, a f64, b f64) !f64 {
	if !gamma_beta_finite_positive(a) || !gamma_beta_finite_positive(b) || math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 || x >= 1.0 {
		return error('dist.beta_pdf: require 0<x<1 and positive a/b')
	}
	log_beta := math.log_gamma(a) + math.log_gamma(b) - math.log_gamma(a + b)
	log_density := (a - 1.0) * math.log(x) + (b - 1.0) * math.log(1.0 - x) - log_beta
	return math.exp(log_density)
}

// beta_cdf returns the regularized incomplete beta I_x(a, b).
pub fn beta_cdf(x f64, a f64, b f64) !f64 {
	if !gamma_beta_finite_positive(a) || !gamma_beta_finite_positive(b) || math.is_nan(x) || math.is_inf(x, 0) || x < 0.0 || x > 1.0 {
		return error('dist.beta_cdf: require 0<=x<=1 and positive a/b')
	}
	return fun.betainc(a, b, x) or { return err }
}
