module dist

import math

fn es_finite_positive(v f64) bool {
	return !math.is_nan(v) && !math.is_inf(v, 0) && v > 0.0
}

// cauchy_sample draws from Cauchy(x0, scale) using inverse transform sampling.
pub fn cauchy_sample(mut rng &RNG, x0 f64, scale f64) !f64 {
	if math.is_nan(x0) || math.is_inf(x0, 0) || !es_finite_positive(scale) {
		return error('dist.cauchy_sample: require finite x0 and positive finite scale')
	}
	u := rng.uniform()
	if u <= 0.0 || u >= 1.0 {
		return error('dist.cauchy_sample: uniform draw out of range')
	}
	return x0 + scale * math.tan(math.pi * (u - 0.5))
}

// laplace_sample draws from Laplace(mu, scale) using inverse transform sampling.
pub fn laplace_sample(mut rng &RNG, mu f64, scale f64) !f64 {
	if math.is_nan(mu) || math.is_inf(mu, 0) || !es_finite_positive(scale) {
		return error('dist.laplace_sample: require finite mu and positive finite scale')
	}
	u := rng.uniform()
	if u <= 0.0 || u >= 1.0 {
		return error('dist.laplace_sample: uniform draw out of range')
	}
	centered := u - 0.5
	sign := if centered < 0.0 { 1.0 } else { -1.0 }
	return mu + sign * scale * math.log(1.0 - 2.0 * math.abs(centered))
}

// logistic_sample draws from Logistic(mu, scale) using inverse transform sampling.
pub fn logistic_sample(mut rng &RNG, mu f64, scale f64) !f64 {
	if math.is_nan(mu) || math.is_inf(mu, 0) || !es_finite_positive(scale) {
		return error('dist.logistic_sample: require finite mu and positive finite scale')
	}
	u := rng.uniform()
	if u <= 0.0 || u >= 1.0 {
		return error('dist.logistic_sample: uniform draw out of range')
	}
	return mu + scale * math.log(u / (1.0 - u))
}

// weibull_sample draws from Weibull(shape, scale) using inverse transform sampling.
pub fn weibull_sample(mut rng &RNG, shape f64, scale f64) !f64 {
	if !es_finite_positive(shape) || !es_finite_positive(scale) {
		return error('dist.weibull_sample: require positive finite shape/scale')
	}
	mut u := rng.uniform()
	if u <= 0.0 {
		u = math.nextafter(0.0, 1.0)
	}
	return scale * math.pow(-math.log(u), 1.0 / shape)
}

// geometric_sample draws the number of failures before the first success.
pub fn geometric_sample(mut rng &RNG, p f64) !int {
	if math.is_nan(p) || math.is_inf(p, 0) || p <= 0.0 || p > 1.0 {
		return error('dist.geometric_sample: require 0<p<=1')
	}
	if p == 1.0 {
		return 0
	}
	mut failures := 0
	for rng.uniform() >= p {
		failures++
		if failures > 1_000_000 {
			return error('dist.geometric_sample: exceeded iteration limit')
		}
	}
	return failures
}
