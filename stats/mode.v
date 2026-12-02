module stats

import math

// mode returns the most frequently occurring value in a non-empty finite
// sample. Ties return the smallest such value.
pub fn mode(values []f64) !f64 {
	if values.len == 0 {
		return error('stats.mode: values must not be empty')
	}
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.mode: values must be finite')
		}
	}
	mut best_value := values[0]
	mut best_count := 0
	for v in values {
		mut count := 0
		for other in values {
			if other == v {
				count++
			}
		}
		if count > best_count || (count == best_count && v < best_value) {
			best_value = v
			best_count = count
		}
	}
	return best_value
}

// trimmed_mean returns the mean of the sample after discarding a fraction
// `proportion` from each tail. proportion must be in [0, 0.5).
pub fn trimmed_mean(values []f64, proportion f64) !f64 {
	if values.len == 0 {
		return error('stats.trimmed_mean: values must not be empty')
	}
	if math.is_nan(proportion) || math.is_inf(proportion, 0) || proportion < 0.0 || proportion >= 0.5 {
		return error('stats.trimmed_mean: proportion must be in [0, 0.5)')
	}
	mut clean := []f64{len: values.len, init: 0.0}
	for i, v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.trimmed_mean: values must be finite')
		}
		clean[i] = v
	}
	mut order := []f64{len: clean.len, init: 0.0}
	for i, v in clean {
		order[i] = v
	}
	// insertion sort
	for i := 1; i < order.len; i++ {
		key := order[i]
		mut j := i - 1
		for j >= 0 && order[j] > key {
			order[j + 1] = order[j]
			j--
		}
		order[j + 1] = key
	}
	trim := int(f64(order.len) * proportion)
	kept := order.len - 2 * trim
	if kept <= 0 {
		return error('stats.trimmed_mean: proportion removes all observations')
	}
	mut sum := 0.0
	for i := trim; i < order.len - trim; i++ {
		sum += order[i]
	}
	return sum / f64(kept)
}
