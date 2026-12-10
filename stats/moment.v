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
	if k == 0 {
		return 1.0
	}
	// Scale by the largest magnitude (at least one) so the sum cannot overflow.
	mut scale := 1.0
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.central_moment: values must be finite')
		}
		av := math.abs(v)
		if av > scale {
			scale = av
		}
	}
	mut mean := 0.0
	for v in values {
		mean += v / scale
	}
	mean = mean / f64(values.len) * scale
	// Divide the base by n^(1/k) so the power cannot overflow before the
	// average is formed.
	base_scale := math.pow(f64(values.len), 1.0 / f64(k))
	mut moment := 0.0
	for v in values {
		moment += math.pow((v - mean) / base_scale, f64(k))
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
	if k == 0 {
		return 1.0
	}
	// Divide the base by n^(1/k) so the power cannot overflow before the
	// average is formed.
	base_scale := math.pow(f64(values.len), 1.0 / f64(k))
	mut moment := 0.0
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.raw_moment: values must be finite')
		}
		moment += math.pow(v / base_scale, f64(k))
	}
	return moment
}
