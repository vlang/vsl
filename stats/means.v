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
	mut sum := 0.0
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) || v <= 0.0 {
			return error('stats.harmonic_mean: values must be positive and finite')
		}
		sum += 1.0 / v
	}
	return f64(values.len) / sum
}

// weighted_mean returns the weighted arithmetic mean of values with weights.
// Weights must be non-negative, finite, and not all zero.
pub fn weighted_mean(values []f64, weights []f64) !f64 {
	if values.len == 0 || values.len != weights.len {
		return error('stats.weighted_mean: samples must be non-empty and equal length')
	}
	mut weighted_sum := 0.0
	mut total_weight := 0.0
	for i, v in values {
		w := weights[i]
		if math.is_nan(v) || math.is_inf(v, 0) || math.is_nan(w) || math.is_inf(w, 0) || w < 0.0 {
			return error('stats.weighted_mean: values must be finite and weights non-negative')
		}
		weighted_sum += v * w
		total_weight += w
	}
	if total_weight == 0.0 {
		return error('stats.weighted_mean: weights must not sum to zero')
	}
	return weighted_sum / total_weight
}
