module stats

import math

// geometric_mean returns the geometric mean of a non-empty sample of positive
// finite values, computed in log space for numerical stability.
pub fn geometric_mean(values []f64) !f64 {
	if values.len == 0 {
		return error('stats.geometric_mean: values must not be empty')
	}
	mut sum := 0.0
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) || v <= 0.0 {
			return error('stats.geometric_mean: values must be positive and finite')
		}
		sum += math.log(v)
	}
	return math.exp(sum / f64(values.len))
}

// harmonic_mean returns the harmonic mean of a non-empty sample of positive
// finite values.
pub fn harmonic_mean(values []f64) !f64 {
	if values.len == 0 {
		return error('stats.harmonic_mean: values must not be empty')
	}
	// Find the smallest value to scale reciprocals and avoid overflow.
	mut min_val := values[0]
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) || v <= 0.0 {
			return error('stats.harmonic_mean: values must be positive and finite')
		}
		if v < min_val {
			min_val = v
		}
	}
	mut scaled_sum := 0.0
	for v in values {
		scaled_sum += min_val / v
	}
	if scaled_sum == 0.0 {
		return error('stats.harmonic_mean: values must be positive and finite')
	}
	return f64(values.len) * min_val / scaled_sum
}

// weighted_mean returns the weighted arithmetic mean of values with weights.
// Weights must be non-negative, finite, and not all zero.
pub fn weighted_mean(values []f64, weights []f64) !f64 {
	if values.len == 0 || values.len != weights.len {
		return error('stats.weighted_mean: samples must be non-empty and equal length')
	}
	for i, v in values {
		w := weights[i]
		if math.is_nan(v) || math.is_inf(v, 0) || math.is_nan(w) || math.is_inf(w, 0) || w < 0.0 {
			return error('stats.weighted_mean: values must be finite and weights non-negative')
		}
	}
	// Range-safe online weighted accumulation.
	mut total_weight := 0.0
	mut mean := 0.0
	for i, v in values {
		w := weights[i]
		total_weight += w
		if total_weight > 0.0 && w != 0.0 {
			mean += (w / total_weight) * (v - mean)
		}
	}
	if total_weight == 0.0 {
		return error('stats.weighted_mean: weights must not sum to zero')
	}
	return mean
}
