module stats

import math

// median_absolute_deviation returns the median of |x_i - median(x)| for a
// non-empty finite sample. This is a robust measure of statistical dispersion.
pub fn median_absolute_deviation(values []f64) !f64 {
	if values.len == 0 {
		return error('stats.median_absolute_deviation: values must not be empty')
	}
	mut clean := []f64{len: values.len, init: 0.0}
	for i, v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.median_absolute_deviation: values must be finite')
		}
		clean[i] = v
	}
	med := quantile(clean, 0.5) or { return err }
	mut deviations := []f64{len: clean.len, init: 0.0}
	for i, v in clean {
		deviations[i] = math.abs(v - med)
	}
	return quantile(deviations, 0.5) or { return err }
}

// standard_error returns the standard error of the mean (sample standard
// deviation divided by sqrt(n)) for a non-empty finite sample.
pub fn standard_error(values []f64) !f64 {
	if values.len < 2 {
		return error('stats.standard_error: need at least two observations')
	}
	summary := summarize(values, 1) or { return err }
	return summary.stddev / math.sqrt(f64(values.len))
}
