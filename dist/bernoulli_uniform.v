module dist

import math

fn bu_finite_probability(p f64) bool {
	return !math.is_nan(p) && !math.is_inf(p, 0) && p >= 0.0 && p <= 1.0
}

// bernoulli_pmf returns P(X = k) for X ~ Bernoulli(p), k in {0, 1}.
pub fn bernoulli_pmf(k int, p f64) !f64 {
	if k < 0 || k > 1 || !bu_finite_probability(p) {
		return error('dist.bernoulli_pmf: require k in {0,1} and 0<=p<=1')
	}
	return if k == 1 { p } else { 1.0 - p }
}

// bernoulli_cdf returns P(X <= k) for X ~ Bernoulli(p).
pub fn bernoulli_cdf(k int, p f64) !f64 {
	if k < 0 || !bu_finite_probability(p) {
		return error('dist.bernoulli_cdf: require k>=0 and 0<=p<=1')
	}
	if k == 0 {
		return 1.0 - p
	}
	return 1.0
}

// discrete_uniform_pmf returns P(X = k) for X uniform on {low..high}.
pub fn discrete_uniform_pmf(k int, low int, high int) !f64 {
	if low > high || k < low || k > high {
		return error('dist.discrete_uniform_pmf: require low<=k<=high')
	}
	return 1.0 / f64(high - low + 1)
}

// discrete_uniform_cdf returns P(X <= k) for X uniform on {low..high}.
pub fn discrete_uniform_cdf(k int, low int, high int) !f64 {
	if low > high {
		return error('dist.discrete_uniform_cdf: require low<=high')
	}
	if k < low {
		return 0.0
	}
	if k >= high {
		return 1.0
	}
	return f64(k - low + 1) / f64(high - low + 1)
}
