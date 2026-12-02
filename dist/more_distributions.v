module dist

import math
import vsl.fun

fn md_finite_positive(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0) && v > 0.0
}

// f_pdf returns the F-distribution density with d1, d2 degrees of freedom at x>0.
pub fn f_pdf(x f64, d1 f64, d2 f64) !f64 {
	if !md_finite_positive(d1) || !md_finite_positive(d2) || math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 {
		return error('dist.f_pdf: require x>0 and positive finite d1/d2')
	}
	log_beta := math.log_gamma(d1 / 2.0) + math.log_gamma(d2 / 2.0) - math.log_gamma((d1 + d2) / 2.0)
	log_density := (d1 / 2.0) * math.log(d1 * x / (d1 * x + d2)) +
		(d2 / 2.0) * math.log(d2 / (d1 * x + d2)) - math.log(x) - log_beta
	return math.exp(log_density)
}

// f_cdf returns P(X <= x) for the F distribution with d1, d2 degrees of freedom.
pub fn f_cdf(x f64, d1 f64, d2 f64) !f64 {
	if !md_finite_positive(d1) || !md_finite_positive(d2) || math.is_nan(x) || math.is_inf(x, 0) || x < 0.0 {
		return error('dist.f_cdf: require x>=0 and positive finite d1/d2')
	}
	if x == 0.0 {
		return 0.0
	}
	z := d1 * x / (d1 * x + d2)
	return fun.betainc(d1 / 2.0, d2 / 2.0, z) or { return err }
}

// lognormal_pdf returns the LogNormal(mu, sigma^2) density at x>0.
pub fn lognormal_pdf(x f64, mu f64, sigma f64) !f64 {
	if math.is_nan(mu) || math.is_inf(mu, 0) || !md_finite_positive(sigma) || math.is_nan(x)
		|| math.is_inf(x, 0) || x <= 0.0 {
		return error('dist.lognormal_pdf: require x>0 and positive finite sigma')
	}
	z := (math.log(x) - mu) / sigma
	return math.exp(-0.5 * z * z) / (x * sigma * math.sqrt(2.0 * math.pi))
}

// lognormal_cdf returns P(X <= x) for LogNormal(mu, sigma^2).
pub fn lognormal_cdf(x f64, mu f64, sigma f64) !f64 {
	if math.is_nan(mu) || math.is_inf(mu, 0) || !md_finite_positive(sigma) || math.is_nan(x)
		|| math.is_inf(x, 0) || x <= 0.0 {
		return error('dist.lognormal_cdf: require x>0 and positive finite sigma')
	}
	z := (math.log(x) - mu) / sigma
	return 0.5 * math.erfc(-z / math.sqrt(2.0))
}

// weibull_pdf returns the Weibull(shape, scale) density at x>0.
pub fn weibull_pdf(x f64, shape f64, scale f64) !f64 {
	if !md_finite_positive(shape) || !md_finite_positive(scale) || math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 {
		return error('dist.weibull_pdf: require x>0 and positive finite shape/scale')
	}
	ratio := x / scale
	return (shape / scale) * math.pow(ratio, shape - 1.0) * math.exp(-math.pow(ratio, shape))
}

// weibull_cdf returns P(X <= x) for Weibull(shape, scale).
pub fn weibull_cdf(x f64, shape f64, scale f64) !f64 {
	if !md_finite_positive(shape) || !md_finite_positive(scale) || math.is_nan(x) || math.is_inf(x, 0) || x < 0.0 {
		return error('dist.weibull_cdf: require x>=0 and positive finite shape/scale')
	}
	if x == 0.0 {
		return 0.0
	}
	return 1.0 - math.exp(-math.pow(x / scale, shape))
}
