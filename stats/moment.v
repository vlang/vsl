module stats

import math

// central_moment returns the k-th central moment about the sample mean:
// (1/n) sum (x_i - mean)^k. k must be non-negative.
pub fn central_moment(values []f64, k int) !f64 {
	if values.len == 0 {
		return error('stats.central_moment: values must not be empty')
	}
	if k < 0 {
		return error('stats.central_moment: k must be non-negative')
	}
	mut sum := 0.0
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.central_moment: values must be finite')
		}
		sum += v
	}
	mean := sum / f64(values.len)
	mut moment := 0.0
	for v in values {
		moment += math.pow(v - mean, f64(k))
	}
	return moment / f64(values.len)
}

// raw_moment returns the k-th raw moment (1/n) sum x_i^k. k must be non-negative.
pub fn raw_moment(values []f64, k int) !f64 {
	if values.len == 0 {
		return error('stats.raw_moment: values must not be empty')
	}
	if k < 0 {
		return error('stats.raw_moment: k must be non-negative')
	}
	mut moment := 0.0
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.raw_moment: values must be finite')
		}
		moment += math.pow(v, f64(k))
	}
	return moment / f64(values.len)
}
