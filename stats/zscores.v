module stats

import math

// z_scores returns the standardized values (x - mean) / stddev for a
// non-empty finite sample, using the sample standard deviation (ddof=1).
pub fn z_scores(values []f64) ![]f64 {
	if values.len < 2 {
		return error('stats.z_scores: need at least two observations')
	}
	summary := summarize(values, 1) or { return err }
	mut result := []f64{len: values.len, init: 0.0}
	for i, v in values {
		result[i] = (v - summary.mean) / summary.stddev
	}
	return result
}

// coefficient_of_variation returns the ratio of the sample standard deviation
// to the mean. The mean must be non-zero.
pub fn coefficient_of_variation(values []f64) !f64 {
	if values.len < 2 {
		return error('stats.coefficient_of_variation: need at least two observations')
	}
	summary := summarize(values, 1) or { return err }
	if summary.mean == 0.0 {
		return error('stats.coefficient_of_variation: mean must be non-zero')
	}
	return summary.stddev / math.abs(summary.mean)
}
