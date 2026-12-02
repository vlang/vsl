module stats

import math

// data_range returns max(values) - min(values) for a non-empty finite sample.
pub fn data_range(values []f64) !f64 {
	if values.len == 0 {
		return error('stats.data_range: values must not be empty')
	}
	mut minimum := math.inf(1)
	mut maximum := math.inf(-1)
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.data_range: values must be finite')
		}
		if v < minimum {
			minimum = v
		}
		if v > maximum {
			maximum = v
		}
	}
	return maximum - minimum
}

// interquartile_range returns Q3 - Q1 (Type 7 linear interpolation) for a
// non-empty finite sample.
pub fn interquartile_range(values []f64) !f64 {
	if values.len == 0 {
		return error('stats.interquartile_range: values must not be empty')
	}
	q1 := quantile(values, 0.25) or { return err }
	q3 := quantile(values, 0.75) or { return err }
	return q3 - q1
}
