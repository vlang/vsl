module dist

fn test_uniform_never_returns_one() {
	// This state made the old 53-bit construction round to exactly 1.0:
	// both PCG draws were 0xffffffff, so x = 2^53 - 1. The 52-bit draw keeps
	// the offset exact and stays strictly below 1 for the same state.
	mut rng := RNG.new(0)
	rng.state = u64(576458553280167936)
	rng.inc = u64(14627225396769193984)
	initial_state := rng.state
	value := rng.uniform()
	assert value > 0.0 && value < 1.0, 'uniform() returned ${value}, expected a draw strictly inside (0, 1)'
	mut replay := RNG.new(0)
	replay.state = initial_state
	replay.inc = rng.inc
	assert replay.uniform() == value, 'the draw must be reproducible'
}
