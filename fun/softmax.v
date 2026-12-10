module fun

import math

// softmax returns the numerically stable softmax of values. The result sums to 1.
// An empty slice returns an empty slice. A +inf entry yields a one-hot output
// (the first +inf receives all mass); NaN propagates.
pub fn softmax(values []f64) []f64 {
	if values.len == 0 {
		return []f64{}
	}
	for v in values {
		if math.is_nan(v) {
			mut out := []f64{len: values.len, init: math.nan()}
			return out
		}
	}
	mut maximum := math.inf(-1)
	for v in values {
		if v > maximum {
			maximum = v
		}
	}
	if math.is_inf(maximum, 1) {
		// one-hot on the first +inf
		mut out := []f64{len: values.len, init: 0.0}
		for i, v in values {
			if math.is_inf(v, 1) {
				out[i] = 1.0
				break
			}
		}
		return out
	}
	mut exps := []f64{len: values.len, init: 0.0}
	mut sum := 0.0
	for i, v in values {
		exps[i] = math.exp(v - maximum)
		sum += exps[i]
	}
	for i in 0 .. exps.len {
		exps[i] /= sum
	}
	return exps
}

// log_softmax returns the numerically stable log-softmax of values.
pub fn log_softmax(values []f64) []f64 {
	if values.len == 0 {
		return []f64{}
	}
	for v in values {
		if math.is_nan(v) {
			mut out := []f64{len: values.len, init: math.nan()}
			return out
		}
	}
	mut maximum := math.inf(-1)
	for v in values {
		if v > maximum {
			maximum = v
		}
	}
	if math.is_inf(maximum, 1) {
		mut out := []f64{len: values.len, init: math.inf(-1)}
		for i, v in values {
			if math.is_inf(v, 1) {
				out[i] = 0.0
				break
			}
		}
		return out
	}
	mut lse := maximum + math.log(0.0)
	mut sum := 0.0
	for v in values {
		sum += math.exp(v - maximum)
	}
	lse = maximum + math.log(sum)
	mut out := []f64{len: values.len, init: 0.0}
	for i, v in values {
		out[i] = v - lse
	}
	return out
}
