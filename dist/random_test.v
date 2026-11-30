module dist

import math

fn test_seeded_sequences_replay_exactly() {
	first := RNG.new(42)
	second := RNG.new(42)
	for _ in 0 .. 1000 {
		assert first.next_u32() == second.next_u32()
	}
	assert first.seed == 42
}

fn test_distinct_seeds_diverge() {
	first := RNG.new(1)
	second := RNG.new(2)
	mut differences := 0
	for _ in 0 .. 100 {
		if first.next_u32() != second.next_u32() {
			differences++
		}
	}
	assert differences > 95
}

fn test_split_streams_are_independent() {
	mut parent := RNG.new(7)
	child := parent.split()
	mut parent_values := []u32{}
	for _ in 0 .. 100 {
		parent_values << parent.next_u32()
	}
	mut child_copy := RNG.new(child.seed)
	for value in parent_values {
		assert child_copy.next_u32() != value || child.seed == parent.seed
	}
	replay := RNG.new(child.seed)
	original := RNG.new(child.seed)
	for _ in 0 .. 100 {
		assert replay.next_u32() == original.next_u32()
	}
}

fn test_fork_is_reproducible() {
	mut root := RNG.new(99)
	left := root.fork(0)
	right := root.fork(1)
	assert left.seed != right.seed
	assert left.seed == root.fork(0).seed
}

fn test_uniform_is_bounded() {
	mut rng := RNG.new(123)
	for _ in 0 .. 50000 {
		value := rng.uniform()
		assert value > 0.0 && value < 1.0
	}
}

fn test_integer_support_and_replay() {
	mut first := RNG.new(5)
	mut second := RNG.new(5)
	mut seen := [false, false, false, false, false]
	for _ in 0 .. 10000 {
		value := first.integer(3, 7)!
		second_value := second.integer(3, 7)!
		assert value == second_value
		assert value >= 3 && value <= 7
		seen[value - 3] = true
	}
	for observed in seen {
		assert observed
	}
}

fn test_normal_moments() {
	mut rng := RNG.new(2024)
	mut total := 0.0
	mut squares := 0.0
	count := 50000
	for _ in 0 .. count {
		value := rng.normal()
		total += value
		squares += value * value
	}
	mean := total / f64(count)
	variance := squares / f64(count) - mean * mean
	assert math.abs(mean) < 0.02
	assert math.abs(variance - 1.0) < 0.03
}

fn test_exponential_moments() {
	mut rng := RNG.new(11)
	mut total := 0.0
	count := 50000
	for _ in 0 .. count {
		value := exponential_sample(mut rng, 2.0)!
		assert value >= 0.0
		total += value
	}
	assert math.abs(total / f64(count) - 0.5) < 0.01
}

fn test_gamma_and_beta_moments() {
	mut rng := RNG.new(77)
	mut gamma_total := 0.0
	mut beta_total := 0.0
	count := 30000
	for _ in 0 .. count {
		gamma_total += gamma_sample(mut rng, 2.0, 3.0)!
		value := beta_sample(mut rng, 2.0, 3.0)!
		assert value > 0.0 && value < 1.0
		beta_total += value
	}
	assert math.abs(gamma_total / f64(count) - 6.0) < 0.15
	assert math.abs(beta_total / f64(count) - 0.4) < 0.02
}

fn test_beta_sample_handles_small_and_large_shapes() {
	mut rng := RNG.new(1234)
	for _ in 0 .. 1000 {
		value := beta_sample(mut rng, 0.001, 0.001)!
		assert value > 0.0 && value < 1.0
		other := beta_sample(mut rng, 0.05, 0.5)!
		assert other > 0.0 && other < 1.0
	}
	large := beta_sample(mut rng, 1e300, 1e300)!
	assert large > 0.0 && large < 1.0
}

fn test_binomial_and_poisson_moments() {
	mut rng := RNG.new(31)
	mut binomial_total := 0
	mut poisson_total := 0
	count := 20000
	for _ in 0 .. count {
		binomial := binomial_sample(mut rng, 10, 0.3)!
		assert binomial >= 0 && binomial <= 10
		binomial_total += binomial
		poisson := poisson_sample(mut rng, 4.0)!
		assert poisson >= 0
		poisson_total += poisson
	}
	assert math.abs(f64(binomial_total) / f64(count) - 3.0) < 0.05
	assert math.abs(f64(poisson_total) / f64(count) - 4.0) < 0.05
}

fn test_pdf_and_cdf_references() {
	assert math.abs(normal_pdf(0.0, 0.0, 1.0)! - 1.0 / math.sqrt(2.0 * math.pi)) < 1e-12
	assert math.abs(normal_cdf(0.0, 0.0, 1.0)! - 0.5) < 1e-12
	assert math.abs(normal_cdf(1.959963984540054, 0.0, 1.0)! - 0.975) < 1e-10
	assert math.abs(exponential_cdf(math.log(2.0), 1.0)! - 0.5) < 1e-12
	assert math.abs(exponential_pdf(0.0, 2.0)! - 2.0) < 1e-12
	assert exponential_pdf(-1.0, 1.0)! == 0.0
	assert math.abs(uniform_pdf(0.5, 0.0, 2.0)! - 0.5) < 1e-12
	assert uniform_pdf(3.0, 0.0, 2.0)! == 0.0
	assert math.abs(uniform_cdf(1.0, 0.0, 2.0)! - 0.5) < 1e-12
}

fn test_uniform_sample_rejects_empty_interval() {
	mut rng := RNG.new(1)
	mut rejected := false
	uniform_sample(mut rng, 2.0, 1.0) or {
		rejected = true
	}
	assert rejected, 'expected an empty interval to be rejected'
}

fn test_normal_sample_rejects_zero_sigma() {
	mut rng := RNG.new(1)
	mut rejected := false
	normal_sample(mut rng, 0.0, 0.0) or {
		rejected = true
	}
	assert rejected, 'expected zero sigma to be rejected'
}

fn test_exponential_sample_rejects_negative_rate() {
	mut rng := RNG.new(1)
	mut rejected := false
	exponential_sample(mut rng, -1.0) or {
		rejected = true
	}
	assert rejected, 'expected a negative rate to be rejected'
}

fn test_gamma_sample_rejects_zero_shape() {
	mut rng := RNG.new(1)
	mut rejected := false
	gamma_sample(mut rng, 0.0, 1.0) or {
		rejected = true
	}
	assert rejected, 'expected zero shape to be rejected'
}

fn test_poisson_sample_rejects_zero_lambda() {
	mut rng := RNG.new(1)
	mut rejected := false
	poisson_sample(mut rng, 0.0) or {
		rejected = true
	}
	assert rejected, 'expected zero lambda to be rejected'
}
