module dist

import math

fn hg_log_choose(n int, k int) !f64 {
	if k < 0 || k > n {
		return math.inf(-1)
	}
	return math.log_gamma(f64(n) + 1.0) - math.log_gamma(f64(k) + 1.0) -
		math.log_gamma(f64(n - k) + 1.0)
}

// hypergeometric_pmf returns P(X = k) when drawing draws items without
// replacement from a population of pop with successes success states.
pub fn hypergeometric_pmf(k int, pop int, successes int, draws int) !f64 {
	if pop < 0 || successes < 0 || successes > pop || draws < 0 || draws > pop {
		return error('dist.hypergeometric_pmf: require 0<=successes<=pop and 0<=draws<=pop')
	}
	lower := if draws > pop - successes { draws - (pop - successes) } else { 0 }
	upper := if draws < successes { draws } else { successes }
	if k < lower || k > upper {
		return 0.0
	}
	log_num := hg_log_choose(successes, k) or { return err } +
		hg_log_choose(pop - successes, draws - k) or { return err }
	log_den := hg_log_choose(pop, draws) or { return err }
	return math.exp(log_num - log_den)
}

// hypergeometric_cdf returns P(X <= k) for the hypergeometric distribution.
pub fn hypergeometric_cdf(k int, pop int, successes int, draws int) !f64 {
	if pop < 0 || successes < 0 || successes > pop || draws < 0 || draws > pop {
		return error('dist.hypergeometric_cdf: require 0<=successes<=pop and 0<=draws<=pop')
	}
	lower := if draws > pop - successes { draws - (pop - successes) } else { 0 }
	upper := if draws < successes { draws } else { successes }
	stop := if k < upper { k } else { upper }
	mut sum := 0.0
	for i := lower; i <= stop; i++ {
		sum += hypergeometric_pmf(i, pop, successes, draws) or { return err }
	}
	return math.min(1.0, sum)
}
