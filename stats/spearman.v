module stats

import math

// ranks returns the 1-based ranks of values, using average ranks for ties.
// Values must be finite.
pub fn ranks(values []f64) ![]f64 {
	if values.len == 0 {
		return error('stats.ranks: values must not be empty')
	}
	for v in values {
		if math.is_nan(v) || math.is_inf(v, 0) {
			return error('stats.ranks: values must be finite')
		}
	}
	mut order := []int{len: values.len, init: 0}
	for i in 0 .. values.len {
		order[i] = i
	}
	// simple insertion sort by value
	for i := 1; i < order.len; i++ {
		key := order[i]
		mut j := i - 1
		for j >= 0 && values[order[j]] > values[key] {
			order[j + 1] = order[j]
			j--
		}
		order[j + 1] = key
	}
	mut result := []f64{len: values.len, init: 0.0}
	mut i := 0
	for i < order.len {
		start := i
		for i + 1 < order.len && values[order[i + 1]] == values[order[start]] {
			i++
		}
		avg := f64(start + i) / 2.0 + 1.0
		for j := start; j <= i; j++ {
			result[order[j]] = avg
		}
		i++
	}
	return result
}

// spearman_correlation returns the Spearman rank correlation coefficient of
// two equal-length finite samples.
pub fn spearman_correlation(x []f64, y []f64) !f64 {
	if x.len < 2 || x.len != y.len {
		return error('stats.spearman_correlation: need at least two equal-length observations')
	}
	rx := ranks(x) or { return err }
	ry := ranks(y) or { return err }
	mut mx := 0.0
	mut my := 0.0
	for i in 0 .. rx.len {
		mx += rx[i]
		my += ry[i]
	}
	mx /= f64(rx.len)
	my /= f64(rx.len)
	mut sxy := 0.0
	mut sxx := 0.0
	mut syy := 0.0
	for i in 0 .. rx.len {
		dx := rx[i] - mx
		dy := ry[i] - my
		sxy += dx * dy
		sxx += dx * dx
		syy += dy * dy
	}
	if sxx == 0.0 || syy == 0.0 {
		return 0.0
	}
	return sxy / math.sqrt(sxx * syy)
}
