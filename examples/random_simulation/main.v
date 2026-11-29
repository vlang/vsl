module main

import math
import vsl.random

fn main() {
	seed := u64(20261129)
	mut root := random.RNG.new(seed)

	mut counts := []int{len: 6}
	for _ in 0 .. 60000 {
		face := root.integer(1, 6)!
		counts[face - 1]++
	}
	println('Dice frequencies (60k rolls): ${counts}')

	left := root.fork(0)
	right := root.fork(1)
	println('Fork seeds: ${left.seed}, ${right.seed}')

	mut first := random.RNG.new(seed)
	mut replay := random.RNG.new(seed)
	println('Replay sequence identical: ${first.next_u64() == replay.next_u64()}')

	mut sampler := random.RNG.new(seed)
	mut total := 0.0
	samples := 20000
	for _ in 0 .. samples {
		total += random.normal_sample(mut sampler, 5.0, 2.0)!
	}
	println('N(5, 4) sample mean: ${total / f64(samples):.6f}')
	println('normal_pdf(5, 5, 2) = ${random.normal_pdf(5.0, 5.0, 2.0)!:.8f}')
	println('normal_cdf(5, 5, 2) = ${random.normal_cdf(5.0, 5.0, 2.0)!:.8f}')
	println('P(Z <= 1.96) = ${random.normal_cdf(1.96, 0.0, 1.0)!:.8f} (exact ${math.erf(1.96 / math.sqrt(2.0)) / 2.0 + 0.5:.8f})')
}
