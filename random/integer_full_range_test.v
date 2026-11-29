module random

fn test_integer_accepts_full_int_range() {
	mut rng := RNG.new(5)
	low := min_int
	high := max_int
	for _ in 0 .. 100 {
		value := rng.integer(low, high)!
		assert value >= low && value <= high
	}
}

fn test_integer_wide_range_stays_in_bounds() {
	mut rng := RNG.new(9)
	low := min_int / 2
	high := max_int / 2
	for _ in 0 .. 1000 {
		value := rng.integer(low, high)!
		assert value >= low && value <= high
	}
}
