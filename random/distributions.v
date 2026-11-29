module random

import math

fn finite_positive(value f64) bool {
	return !math.is_nan(value) && !math.is_inf(value, 0) && value > 0.0
}

// uniform_sample draws from U(low, high). The interval must be non-empty.
pub fn uniform_sample(mut rng &RNG, low f64, high f64) !f64 {
	if math.is_nan(low) || math.is_nan(high) || math.is_inf(low, 0) || math.is_inf(high, 0)
		|| low >= high {
		return error('random.uniform_sample: require finite low < high')
	}
	return low + (high - low) * rng.uniform()
}

// normal_sample draws from N(mu, sigma^2). sigma must be positive and finite.
pub fn normal_sample(mut rng &RNG, mu f64, sigma f64) !f64 {
	if math.is_nan(mu) || math.is_inf(mu, 0) || !finite_positive(sigma) {
		return error('random.normal_sample: require finite mu and positive finite sigma')
	}
	return mu + sigma * rng.normal()
}

// exponential_sample draws from Exp(lambda) with rate lambda > 0.
pub fn exponential_sample(mut rng &RNG, lambda f64) !f64 {
	if !finite_positive(lambda) {
		return error('random.exponential_sample: lambda must be positive and finite')
	}
	return -math.log(rng.uniform()) / lambda
}

// gamma_sample draws from Gamma(shape, scale) using Marsaglia-Tsang rejection
// for shape >= 1 and the boost trick below it. Both parameters must be positive.
pub fn gamma_sample(mut rng &RNG, shape f64, scale f64) !f64 {
	if !finite_positive(shape) || !finite_positive(scale) {
		return error('random.gamma_sample: shape and scale must be positive and finite')
	}
	if shape < 1.0 {
		shifted := gamma_sample(mut rng, shape + 1.0, scale) or {
			return err
		}
		return shifted * math.pow(rng.uniform(), 1.0 / shape)
	}
	d := shape - 1.0 / 3.0
	c := 1.0 / math.sqrt(9.0 * d)
	for {
		x := rng.normal()
		v := 1.0 + c * x
		if v <= 0.0 {
			continue
		}
		cubed := v * v * v
		u := rng.uniform()
		if u < 1.0 - 0.0331 * x * x * x * x {
			return d * cubed * scale
		}
		if math.log(u) < 0.5 * x * x + d * (1.0 - cubed + math.log(cubed)) {
			return d * cubed * scale
		}
	}
}

// beta_sample draws from Beta(a, b) via two gamma draws.
pub fn beta_sample(mut rng &RNG, a f64, b f64) !f64 {
	if !finite_positive(a) || !finite_positive(b) {
		return error('random.beta_sample: a and b must be positive and finite')
	}
	x := gamma_sample(mut rng, a, 1.0) or {
		return err
	}
	y := gamma_sample(mut rng, b, 1.0) or {
		return err
	}
	return x / (x + y)
}

// binomial_sample draws from Binomial(n, p) by summing Bernoulli trials. It is
// O(n), so large n should use a normal or Poisson approximation instead.
pub fn binomial_sample(mut rng &RNG, n int, p f64) !int {
	if n < 0 || math.is_nan(p) || math.is_inf(p, 0) || p < 0.0 || p > 1.0 {
		return error('random.binomial_sample: require n >= 0 and 0 <= p <= 1')
	}
	mut successes := 0
	for _ in 0 .. n {
		if rng.uniform() < p {
			successes++
		}
	}
	return successes
}

// poisson_sample draws from Poisson(lambda). Small rates use the product method;
// lambda >= 30 uses a rounded normal approximation, documented as an
// approximation rather than an exact draw.
pub fn poisson_sample(mut rng &RNG, lambda f64) !int {
	// The draw is returned as an int, so the rounded normal approximation has
	// to stay representable. Half of max_int leaves room for the sqrt(lambda)
	// term on both 32-bit and 64-bit int builds.
	if !finite_positive(lambda) || lambda > f64(max_int) / 2.0 {
		return error('random.poisson_sample: lambda must be positive, finite, and within the supported int range')
	}
	if lambda < 30.0 {
		limit := math.exp(-lambda)
		mut product := 1.0
		mut count := 0
		for {
			product *= rng.uniform()
			if product <= limit {
				return count
			}
			count++
		}
	}
	count := int(math.round(lambda + math.sqrt(lambda) * rng.normal()))
	return if count < 0 { 0 } else { count }
}

// normal_pdf is the N(mu, sigma^2) density.
pub fn normal_pdf(x f64, mu f64, sigma f64) !f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || math.is_nan(mu) || math.is_inf(mu, 0)
		|| !finite_positive(sigma) {
		return error('random.normal_pdf: require finite arguments and positive sigma')
	}
	z := (x - mu) / sigma
	return math.exp(-0.5 * z * z) / (sigma * math.sqrt(2.0 * math.pi))
}

// normal_cdf is the N(mu, sigma^2) cumulative distribution function.
pub fn normal_cdf(x f64, mu f64, sigma f64) !f64 {
	if math.is_nan(x) || math.is_inf(x, 0) || math.is_nan(mu) || math.is_inf(mu, 0)
		|| !finite_positive(sigma) {
		return error('random.normal_cdf: require finite arguments and positive sigma')
	}
	return 0.5 * math.erfc(-(x - mu) / (sigma * math.sqrt(2.0)))
}

// exponential_pdf is the Exp(lambda) density; it is zero for negative x.
pub fn exponential_pdf(x f64, lambda f64) !f64 {
	if !finite_positive(lambda) || math.is_nan(x) || math.is_inf(x, 0) {
		return error('random.exponential_pdf: require finite x and positive lambda')
	}
	if x < 0.0 {
		return 0.0
	}
	return lambda * math.exp(-lambda * x)
}

// exponential_cdf is the Exp(lambda) cumulative distribution function.
pub fn exponential_cdf(x f64, lambda f64) !f64 {
	if !finite_positive(lambda) || math.is_nan(x) || math.is_inf(x, 0) {
		return error('random.exponential_cdf: require finite x and positive lambda')
	}
	if x < 0.0 {
		return 0.0
	}
	return 1.0 - math.exp(-lambda * x)
}

// uniform_pdf is the U(a, b) density, zero outside the interval.
pub fn uniform_pdf(x f64, a f64, b f64) !f64 {
	if math.is_nan(a) || math.is_nan(b) || math.is_inf(a, 0) || math.is_inf(b, 0)
		|| a >= b || math.is_nan(x) || math.is_inf(x, 0) {
		return error('random.uniform_pdf: require finite arguments and a < b')
	}
	if x < a || x > b {
		return 0.0
	}
	return 1.0 / (b - a)
}

// uniform_cdf is the U(a, b) cumulative distribution function.
pub fn uniform_cdf(x f64, a f64, b f64) !f64 {
	if math.is_nan(a) || math.is_nan(b) || math.is_inf(a, 0) || math.is_inf(b, 0)
		|| a >= b || math.is_nan(x) || math.is_inf(x, 0) {
		return error('random.uniform_cdf: require finite arguments and a < b')
	}
	if x <= a {
		return 0.0
	}
	if x >= b {
		return 1.0
	}
	return (x - a) / (b - a)
}
