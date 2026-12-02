module dist

import math

fn cls_finite(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0)
}

fn cls_positive(v f64) bool {
	return cls_finite(v) && v > 0.0
}

// cauchy_pdf returns the Cauchy(x0, scale) density.
pub fn cauchy_pdf(x f64, x0 f64, scale f64) !f64 {
	if !cls_finite(x) || !cls_finite(x0) || !cls_positive(scale) {
		return error('dist.cauchy_pdf: require finite x/x0 and positive finite scale')
	}
	z := (x - x0) / scale
	return 1.0 / (math.pi * scale * (1.0 + z * z))
}

// cauchy_cdf returns P(X <= x) for Cauchy(x0, scale).
pub fn cauchy_cdf(x f64, x0 f64, scale f64) !f64 {
	if !cls_finite(x) || !cls_finite(x0) || !cls_positive(scale) {
		return error('dist.cauchy_cdf: require finite x/x0 and positive finite scale')
	}
	if math.is_inf(x, 1) {
		return 1.0
	}
	if math.is_inf(x, -1) {
		return 0.0
	}
	return 0.5 + math.atan((x - x0) / scale) / math.pi
}

// laplace_pdf returns the Laplace(mu, scale) density.
pub fn laplace_pdf(x f64, mu f64, scale f64) !f64 {
	if !cls_finite(x) || !cls_finite(mu) || !cls_positive(scale) {
		return error('dist.laplace_pdf: require finite x/mu and positive finite scale')
	}
	return math.exp(-math.abs(x - mu) / scale) / (2.0 * scale)
}

// laplace_cdf returns P(X <= x) for Laplace(mu, scale).
pub fn laplace_cdf(x f64, mu f64, scale f64) !f64 {
	if !cls_finite(x) || !cls_finite(mu) || !cls_positive(scale) {
		return error('dist.laplace_cdf: require finite x/mu and positive finite scale')
	}
	z := (x - mu) / scale
	if z < 0.0 {
		return 0.5 * math.exp(z)
	}
	return 1.0 - 0.5 * math.exp(-z)
}

// logistic_pdf returns the Logistic(mu, scale) density.
pub fn logistic_pdf(x f64, mu f64, scale f64) !f64 {
	if !cls_finite(x) || !cls_finite(mu) || !cls_positive(scale) {
		return error('dist.logistic_pdf: require finite x/mu and positive finite scale')
	}
	z := (x - mu) / scale
	ez := math.exp(-z)
	return ez / (scale * (1.0 + ez) * (1.0 + ez))
}

// logistic_cdf returns P(X <= x) for Logistic(mu, scale).
pub fn logistic_cdf(x f64, mu f64, scale f64) !f64 {
	if !cls_finite(x) || !cls_finite(mu) || !cls_positive(scale) {
		return error('dist.logistic_cdf: require finite x/mu and positive finite scale')
	}
	return 1.0 / (1.0 + math.exp(-(x - mu) / scale))
}
