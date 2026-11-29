module random

fn test_poisson_sample_rejects_lambda_beyond_safe_bound() {
	mut rng := RNG.new(1)
	if _ := poisson_sample(mut rng, 1e19) {
		assert false, 'lambda beyond the supported bound must be rejected'
	}
}
