module dist

import math

fn geo_nb_finite_probability(p f64) bool {
	return !math.is_nan(p) && !math.is_inf(p, 0) && p > 0.0 && p <= 1.0
}

// geometric_pmf returns P(X = k) for the number of failures before the first
// success, X ~ Geometric(p), k >= 0.
pub fn geometric_pmf(k int, p f64) !f64 {
	if k < 0 || !geo_nb_finite_probability(p) {
		return error('dist.geometric_pmf: require k>=0 and 0<p<=1')
	}
	if p == 1.0 {
		return if k == 0 { 1.0 } else { 0.0 }
	}
	return math.exp(f64(k) * math.log(1.0 - p) + math.log(p))
}

// geometric_cdf returns P(X <= k) for X ~ Geometric(p).
pub fn geometric_cdf(k int, p f64) !f64 {
	if k < 0 || !geo_nb_finite_probability(p) {
		return error('dist.geometric_cdf: require k>=0 and 0<p<=1')
	}
	if p == 1.0 {
		return 1.0
	}
	return 1.0 - math.exp(f64(k + 1) * math.log(1.0 - p))
}

// negative_binomial_pmf returns P(X = k) for the number of failures before r
// successes, X ~ NegBinomial(r, p), k >= 0 and r > 0.
pub fn negative_binomial_pmf(k int, r int, p f64) !f64 {
	if k < 0 || r <= 0 || !geo_nb_finite_probability(p) {
		return error('dist.negative_binomial_pmf: require k>=0, r>0 and 0<p<=1')
	}
	if p == 1.0 {
		return if k == 0 { 1.0 } else { 0.0 }
	}
	log_binom := math.log_gamma(f64(k + r)) - math.log_gamma(f64(k) + 1.0) - math.log_gamma(f64(r))
	return math.exp(log_binom + f64(r) * math.log(p) + f64(k) * math.log(1.0 - p))
}

// negative_binomial_cdf returns P(X <= k) for X ~ NegBinomial(r, p).
pub fn negative_binomial_cdf(k int, r int, p f64) !f64 {
	if k < 0 || r <= 0 || !geo_nb_finite_probability(p) {
		return error('dist.negative_binomial_cdf: require k>=0, r>0 and 0<p<=1')
	}
	mut sum := 0.0
	for i := 0; i <= k; i++ {
		sum += negative_binomial_pmf(i, r, p) or { return err }
	}
	return math.min(1.0, sum)
}
