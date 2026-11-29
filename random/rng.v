module random

import math

// RNG is a seeded PCG32 generator. Each instance owns its state, so independent
// generators never interfere. A given seed reproduces the same sequence for a
// documented algorithm version (PCG-XSH-RR 32, splitmix64 seeding).
pub struct RNG {
pub:
	seed u64
mut:
	state u64
	inc   u64
	spare f64 = math.nan()
}

fn mix64(value u64) u64 {
	mut z := value
	z ^= z >> 30
	z *= 0xbf58476d1ce4e5b9
	z ^= z >> 27
	z *= 0x94d049bb133111eb
	z ^= z >> 31
	return z
}

// RNG.new returns a generator initialized from seed.
pub fn RNG.new(seed u64) &RNG {
	mixed := mix64(seed)
	return &RNG{
		seed:  seed
		state: mixed
		inc:   (mix64(seed ^ 0x9e3779b97f4a7c15) << 1) | 1
	}
}

// next_u32 returns the next 32-bit value from the generator.
pub fn (mut rng RNG) next_u32() u32 {
	old_state := rng.state
	rng.state = old_state * 6364136223846793005 + rng.inc
	shifted := u32(((old_state >> 18) ^ old_state) >> 27)
	rotation := u32(old_state >> 59)
	return (shifted >> rotation) | (shifted << ((-rotation) & 31))
}

// next_u64 combines two 32-bit draws into a 64-bit value.
pub fn (mut rng RNG) next_u64() u64 {
	return (u64(rng.next_u32()) << 32) | u64(rng.next_u32())
}

// uniform returns a value strictly inside (0, 1) using 53 bits of precision.
pub fn (mut rng RNG) uniform() f64 {
	high := u64(rng.next_u32() >> 6)
	low := u64(rng.next_u32() >> 5)
	value := (f64((high << 27) | low) + 0.5) / 9007199254740992.0
	// At x = 2^53 - 1 the .5 ties to even and rounds up to 2^53, giving 1.0.
	// Return the largest representable draw below 1 for that one state.
	return if value >= 1.0 { 9007199254740991.0 / 9007199254740992.0 } else { value }
}

// normal returns a standard normal draw using Box-Muller with a cached spare.
pub fn (mut rng RNG) normal() f64 {
	if !math.is_nan(rng.spare) {
		value := rng.spare
		rng.spare = math.nan()
		return value
	}
	mut radius_squared := 0.0
	mut x := 0.0
	mut y := 0.0
	for {
		x = 2.0 * rng.uniform() - 1.0
		y = 2.0 * rng.uniform() - 1.0
		radius_squared = x * x + y * y
		if radius_squared > 0.0 && radius_squared < 1.0 {
			break
		}
	}
	factor := math.sqrt(-2.0 * math.log(radius_squared) / radius_squared)
	rng.spare = y * factor
	return x * factor
}

// integer returns a uniform integer in the inclusive range [low, high].
pub fn (mut rng RNG) integer(low int, high int) !int {
	if low > high {
		return error('random.integer: low must not exceed high')
	}
	// u64 wraps the inclusive width of the full int range to 0; that case maps
	// every 64-bit candidate to an int bit pattern and needs no rejection.
	span := u64(high) - u64(low) + 1
	for {
		candidate := rng.next_u64()
		if span == 0 {
			return int(candidate)
		}
		limit := u64(0xffffffffffffffff) - u64(0xffffffffffffffff) % span
		if candidate < limit {
			return int(u64(low) + candidate % span)
		}
	}
}

// split derives a new independent stream from the current generator. Advancing
// the child never changes the parent, and both are reproducible from seeds.
pub fn (mut rng RNG) split() &RNG {
	return RNG.new(rng.next_u64())
}

// fork returns an independent generator seeded from a fixed seed without
// advancing the caller. Useful when many streams must be reproducible.
pub fn (mut rng RNG) fork(index u64) &RNG {
	return RNG.new(mix64(rng.seed ^ mix64(index)))
}
