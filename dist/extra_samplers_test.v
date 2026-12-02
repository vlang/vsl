module dist

import math

fn test_extra_samplers_finite() {
	mut rng := RNG.new(12345)
	for _ in 0 .. 100 {
		a := cauchy_sample(mut rng, 0.0, 1.0)!
		b := laplace_sample(mut rng, 0.0, 1.0)!
		c := logistic_sample(mut rng, 0.0, 1.0)!
		d := weibull_sample(mut rng, 2.0, 1.0)!
		e := geometric_sample(mut rng, 0.5)!
		assert !math.is_nan(a)
		assert !math.is_nan(b)
		assert !math.is_nan(c)
		assert d >= 0.0
		assert e >= 0
	}
}

fn test_extra_samplers_domains() {
	mut rng := RNG.new(1)
	if _ := cauchy_sample(mut rng, 0.0, 0.0) {
		assert false, 'expected error for scale=0'
	}
	if _ := laplace_sample(mut rng, 0.0, -1.0) {
		assert false, 'expected error for negative scale'
	}
	if _ := logistic_sample(mut rng, 0.0, 0.0) {
		assert false, 'expected error for scale=0'
	}
	if _ := weibull_sample(mut rng, 0.0, 1.0) {
		assert false, 'expected error for shape=0'
	}
	if _ := geometric_sample(mut rng, 0.0) {
		assert false, 'expected error for p=0'
	}
}
