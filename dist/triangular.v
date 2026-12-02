module dist

import math
import vsl.fun

fn tb_finite(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0)
}

// triangular_pdf returns the triangular distribution density on [a, b] with mode c.
pub fn triangular_pdf(x f64, a f64, b f64, c f64) !f64 {
	if !tb_finite(x) || !tb_finite(a) || !tb_finite(b) || !tb_finite(c) || a >= b || c < a || c > b {
		return error('dist.triangular_pdf: require a<b, a<=c<=b and finite arguments')
	}
	if x < a || x > b {
		return 0.0
	}
	if x <= c {
		return 2.0 * (x - a) / ((b - a) * (c - a))
	}
	return 2.0 * (b - x) / ((b - a) * (b - c))
}

// triangular_cdf returns P(X <= x) for the triangular distribution.
pub fn triangular_cdf(x f64, a f64, b f64, c f64) !f64 {
	if !tb_finite(x) || !tb_finite(a) || !tb_finite(b) || !tb_finite(c) || a >= b || c < a || c > b {
		return error('dist.triangular_cdf: require a<b, a<=c<=b and finite arguments')
	}
	if x <= a {
		return 0.0
	}
	if x >= b {
		return 1.0
	}
	if x <= c {
		return (x - a) * (x - a) / ((b - a) * (c - a))
	}
	return 1.0 - (b - x) * (b - x) / ((b - a) * (b - c))
}

// beta_prime_pdf returns the beta prime (beta type II) density for x>0.
pub fn beta_prime_pdf(x f64, a f64, b f64) !f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || x <= 0.0 || math.is_nan(a) || math.is_inf(a, 0)
		|| math.is_nan(b) || math.is_inf(b, 0) || a <= 0.0 || b <= 0.0 {
		return error('dist.beta_prime_pdf: require x>0 and positive finite a/b')
	}
	log_beta := math.log_gamma(a) + math.log_gamma(b) - math.log_gamma(a + b)
	return math.exp((a - 1.0) * math.log(x) - (a + b) * math.log(1.0 + x) - log_beta)
}

// beta_prime_cdf returns P(X <= x) for the beta prime distribution.
pub fn beta_prime_cdf(x f64, a f64, b f64) !f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || x < 0.0 || math.is_nan(a) || math.is_inf(a, 0)
		|| math.is_nan(b) || math.is_inf(b, 0) || a <= 0.0 || b <= 0.0 {
		return error('dist.beta_prime_cdf: require x>=0 and positive finite a/b')
	}
	if x == 0.0 {
		return 0.0
	}
	return fun.betainc(a, b, x / (1.0 + x)) or { return err }
}
