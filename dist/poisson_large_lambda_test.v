module dist

import math

fn test_poisson_sample_rejects_lambda_beyond_safe_bound() {
	mut rng := RNG.new(1)
	for lambda in [1e10, 1e19, math.inf(1)] {
		if _ := poisson_sample(mut rng, lambda) {
			assert false, 'lambda ${lambda} beyond 1e9 must be rejected'
		}
	}
	value := poisson_sample(mut rng, 1e9)!
	assert value >= 0
	assert math.abs(f64(value) - 1e9) < 1e7
}

fn test_binomial_sample_rejects_oversized_n() {
	mut rng := RNG.new(1)
	if _ := binomial_sample(mut rng, 1000001, 0.5) {
		assert false, 'n above the documented 1000000 cap must be rejected'
	}
}
