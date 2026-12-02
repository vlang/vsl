module dist

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) <= tolerance, 'got ${actual}, expected ${expected}'
}

fn test_pareto() {
	// Pareto(1,1): pdf(2)=1/4, cdf(2)=1/2
	assert_close(pareto_pdf(2.0, 1.0, 1.0)!, 0.25, 1e-14)
	assert_close(pareto_cdf(2.0, 1.0, 1.0)!, 0.5, 1e-14)
	assert pareto_cdf(0.5, 1.0, 1.0)! == 0.0
}

fn test_rayleigh() {
	// Rayleigh(sigma=1): cdf(1) = 1 - exp(-0.5)
	assert_close(rayleigh_cdf(1.0, 1.0)!, 1.0 - math.exp(-0.5), 1e-14)
	assert_close(rayleigh_pdf(1.0, 1.0)!, math.exp(-0.5), 1e-14)
}

fn test_gumbel() {
	// Gumbel(0,1): cdf(0)=exp(-1), pdf(0)=exp(-1)
	assert_close(gumbel_cdf(0.0, 0.0, 1.0)!, math.exp(-1.0), 1e-14)
	assert_close(gumbel_pdf(0.0, 0.0, 1.0)!, math.exp(-1.0), 1e-14)
}

fn test_pareto_rayleigh_domains() {
	if _ := pareto_pdf(0.5, 1.0, 1.0) {
		assert false, 'expected error for x<xm'
	}
	if _ := rayleigh_pdf(-1.0, 1.0) {
		assert false, 'expected error for negative x'
	}
	if _ := gumbel_cdf(0.0, 0.0, 0.0) {
		assert false, 'expected error for beta=0'
	}
}
