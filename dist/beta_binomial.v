module dist

import math

fn bb_finite_positive(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0) && v > 0.0
}

// beta_binomial_pmf returns P(X = k) for the beta-binomial distribution with
// n trials and shape parameters a, b.
pub fn beta_binomial_pmf(k int, n int, a f64, b f64) !f64 {
	if n < 0 || k < 0 || k > n || !bb_finite_positive(a) || !bb_finite_positive(b) {
		return error('dist.beta_binomial_pmf: require 0<=k<=n and positive finite a/b')
	}
	log_binom := math.log_gamma(f64(n) + 1.0) - math.log_gamma(f64(k) + 1.0) -
		math.log_gamma(f64(n - k) + 1.0)
	log_beta_num := math.log_gamma(f64(k) + a) + math.log_gamma(f64(n - k) + b) -
		math.log_gamma(f64(n) + a + b)
	log_beta_den := math.log_gamma(a) + math.log_gamma(b) - math.log_gamma(a + b)
	return math.exp(log_binom + log_beta_num - log_beta_den)
}

// beta_binomial_cdf returns P(X <= k) for the beta-binomial distribution.
pub fn beta_binomial_cdf(k int, n int, a f64, b f64) !f64 {
	if n < 0 || k < 0 || !bb_finite_positive(a) || !bb_finite_positive(b) {
		return error('dist.beta_binomial_cdf: require k>=0 and positive finite a/b')
	}
	stop := if k < n { k } else { n }
	mut sum := 0.0
	for i := 0; i <= stop; i++ {
		sum += beta_binomial_pmf(i, n, a, b) or { return err }
	}
	return math.min(1.0, sum)
}
