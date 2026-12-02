module dist

import math

// yule_simon_pmf returns P(X = k) for the Yule-Simon distribution with shape rho>0.
pub fn yule_simon_pmf(k int, rho f64) !f64 {
	if k < 1 || math.is_nan(rho) || math.is_inf(rho, 0) || rho <= 0.0 {
		return error('dist.yule_simon_pmf: require k>=1 and positive finite rho')
	}
	log_b := math.log(rho) + math.log_gamma(f64(k)) + math.log_gamma(rho + 1.0) -
		math.log_gamma(f64(k) + rho + 1.0)
	return math.exp(log_b)
}

// yule_simon_cdf returns P(X <= k) for the Yule-Simon distribution.
pub fn yule_simon_cdf(k int, rho f64) !f64 {
	if k < 1 || math.is_nan(rho) || math.is_inf(rho, 0) || rho <= 0.0 {
		return error('dist.yule_simon_cdf: require k>=1 and positive finite rho')
	}
	log_survival := math.log(f64(k)) + math.log_gamma(f64(k)) + math.log_gamma(rho + 1.0) -
		math.log_gamma(f64(k) + rho + 1.0)
	survival := math.exp(log_survival)
	return math.max(0.0, 1.0 - survival)
}
