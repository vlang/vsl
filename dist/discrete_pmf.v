module dist

import math

const discrete_max_support = 100000

fn discrete_finite_positive(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0) && v > 0.0
}

// poisson_pmf returns P(X = k) for X ~ Poisson(lambda).
pub fn poisson_pmf(k int, lambda f64) !f64 {
	if k < 0 || !discrete_finite_positive(lambda) {
		return error('dist.poisson_pmf: require k>=0 and positive finite lambda')
	}
	return math.exp(f64(k) * math.log(lambda) - lambda - math.log_gamma(f64(k) + 1.0))
}

// poisson_cdf returns P(X <= k) for X ~ Poisson(lambda).
pub fn poisson_cdf(k int, lambda f64) !f64 {
	if k < 0 || !discrete_finite_positive(lambda) {
		return error('dist.poisson_cdf: require k>=0 and positive finite lambda')
	}
	mut term := math.exp(-lambda)
	mut sum := term
	limit := if k < discrete_max_support { k } else { discrete_max_support }
	for i := 1; i <= limit; i++ {
		term *= lambda / f64(i)
		if term == 0.0 {
			break
		}
		sum += term
	}
	return math.min(1.0, sum)
}

// binomial_pmf returns P(X = k) for X ~ Binomial(n, p).
pub fn binomial_pmf(n int, k int, p f64) !f64 {
	if n < 0 || k < 0 || k > n || math.is_nan(p) || math.is_inf(p, 0) || p < 0.0 || p > 1.0 {
		return error('dist.binomial_pmf: require 0<=k<=n and 0<=p<=1')
	}
	if p == 0.0 {
		return if k == 0 { 1.0 } else { 0.0 }
	}
	if p == 1.0 {
		return if k == n { 1.0 } else { 0.0 }
	}
	log_binom := math.log_gamma(f64(n) + 1.0) - math.log_gamma(f64(k) + 1.0) -
		math.log_gamma(f64(n - k) + 1.0)
	return math.exp(log_binom + f64(k) * math.log(p) + f64(n - k) * math.log(1.0 - p))
}

// binomial_cdf returns P(X <= k) for X ~ Binomial(n, p).
pub fn binomial_cdf(n int, k int, p f64) !f64 {
	if n < 0 || k < 0 || math.is_nan(p) || math.is_inf(p, 0) || p < 0.0 || p > 1.0 {
		return error('dist.binomial_cdf: require k>=0 and 0<=p<=1')
	}
	mut limit := if k < n { k } else { n }
	if limit > discrete_max_support {
		limit = discrete_max_support
	}
	mut sum := 0.0
	for i := 0; i <= limit; i++ {
		sum += binomial_pmf(n, i, p) or { return err }
	}
	return math.min(1.0, sum)
}
