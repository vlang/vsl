module stats

import math

fn moments_mean(values []f64) f64 {
	mut sum := 0.0
	for v in values {
		sum += v
	}
	return sum / f64(values.len)
}

// skewness returns the population (biased) third standardized moment of values.
// The sample must contain at least three finite observations.
pub fn skewness(values []f64) !f64 {
	if values.len < 3 {
		return error('stats.skewness: need at least three observations')
	}
	mean := moments_mean(values)
	mut m2 := 0.0
	mut m3 := 0.0
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.skewness: values must be finite')
		}
		d := v - mean
		m2 += d * d
		m3 += d * d * d
	}
	if m2 == 0.0 {
		return 0.0
	}
	return m3 / f64(values.len) / math.pow(m2 / f64(values.len), 1.5)
}

// excess_kurtosis returns the population (biased) fourth standardized moment
// minus 3. The sample must contain at least four finite observations.
pub fn excess_kurtosis(values []f64) !f64 {
	if values.len < 4 {
		return error('stats.excess_kurtosis: need at least four observations')
	}
	mean := moments_mean(values)
	mut m2 := 0.0
	mut m4 := 0.0
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.excess_kurtosis: values must be finite')
		}
		d := v - mean
		d2 := d * d
		m2 += d2
		m4 += d2 * d2
	}
	if m2 == 0.0 {
		return 0.0
	}
	return m4 / f64(values.len) / math.pow(m2 / f64(values.len), 2.0) - 3.0
}
