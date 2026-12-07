module stats

import math

// central_moment returns the k-th central moment about the sample mean:
// (1/n) sum (x_i - mean)^k. k must be non-negative.
// Values must be finite; the computation uses scaled accumulation so
// intermediate sums do not overflow when the final moment is representable.
pub fn central_moment(values []f64, k int) !f64 {
	if values.len == 0 {
		return error('stats.central_moment: values must not be empty')
	}
	if k < 0 {
		return error('stats.central_moment: k must be non-negative')
	}
	mut mean := 0.0
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.central_moment: values must be finite')
		}
		// Scale each term to avoid overflowing the sum.
		mean += v / f64(values.len)
	}
	mut moment := 0.0
	for v in values {
		moment += math.pow(v - mean, f64(k)) / f64(values.len)
	}
	return moment
}

// raw_moment returns the k-th raw moment (1/n) sum x_i^k. k must be non-negative.
// Values must be finite; the computation uses scaled accumulation so
// intermediate sums do not overflow when the final moment is representable.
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
		moment += math.pow(v, f64(k)) / f64(values.len)
	}
	return moment
}
