module dist

import math

fn prg_finite_positive(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0) && v > 0.0
}

// pareto_pdf returns the Pareto(xm, alpha) density for x >= xm.
pub fn pareto_pdf(x f64, xm f64, alpha f64) !f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || !prg_finite_positive(xm) || !prg_finite_positive(alpha) || x < xm {
		return error('dist.pareto_pdf: require x>=xm and positive finite xm/alpha')
	}
	return alpha * math.pow(xm, alpha) / math.pow(x, alpha + 1.0)
}

// pareto_cdf returns P(X <= x) for Pareto(xm, alpha).
pub fn pareto_cdf(x f64, xm f64, alpha f64) !f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || !prg_finite_positive(xm) || !prg_finite_positive(alpha) {
		return error('dist.pareto_cdf: require finite x and positive finite xm/alpha')
	}
	if x < xm {
		return 0.0
	}
	return 1.0 - math.pow(xm / x, alpha)
}

// rayleigh_pdf returns the Rayleigh(sigma) density at x >= 0.
pub fn rayleigh_pdf(x f64, sigma f64) !f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || !prg_finite_positive(sigma) || x < 0.0 {
		return error('dist.rayleigh_pdf: require x>=0 and positive finite sigma')
	}
	return x * math.exp(-x * x / (2.0 * sigma * sigma)) / (sigma * sigma)
}

// rayleigh_cdf returns P(X <= x) for Rayleigh(sigma).
pub fn rayleigh_cdf(x f64, sigma f64) !f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || !prg_finite_positive(sigma) || x < 0.0 {
		return error('dist.rayleigh_cdf: require x>=0 and positive finite sigma')
	}
	return 1.0 - math.exp(-x * x / (2.0 * sigma * sigma))
}

// gumbel_pdf returns the Gumbel(mu, beta) density.
pub fn gumbel_pdf(x f64, mu f64, beta f64) !f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || math.is_nan(mu) || math.is_inf(mu, 0) || !prg_finite_positive(beta) {
		return error('dist.gumbel_pdf: require finite x/mu and positive finite beta')
	}
	z := (x - mu) / beta
	return math.exp(-(z + math.exp(-z))) / beta
}

// gumbel_cdf returns P(X <= x) for Gumbel(mu, beta).
pub fn gumbel_cdf(x f64, mu f64, beta f64) !f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || math.is_nan(mu) || math.is_inf(mu, 0) || !prg_finite_positive(beta) {
		return error('dist.gumbel_cdf: require finite x/mu and positive finite beta')
	}
	return math.exp(-math.exp(-(x - mu) / beta))
}
