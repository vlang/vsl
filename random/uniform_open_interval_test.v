module random

fn test_uniform_never_returns_one() {
	// This state makes both PCG draws 0xffffffff, so x = 2^53 - 1 and the
	// unclamped (x + 0.5) / 2^53 rounds up to exactly 1.0.
	mut rng := RNG.new(0)
	rng.state = u64(576458553280167936)
	rng.inc = u64(14627225396769193984)
	value := rng.uniform()
	assert value > 0.0 && value < 1.0, 'uniform() returned ${value}, expected a draw strictly inside (0, 1)'
}
