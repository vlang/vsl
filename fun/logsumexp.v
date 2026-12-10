module fun

import math

// logsumexp returns log(sum(exp(x_i))) for the finite entries of values,
// computed stably by factoring out the maximum. Returns -inf for an empty
// slice or when every entry is -inf. A NaN entry propagates NaN; +inf
// propagates +inf.
pub fn logsumexp(values []f64) f64 {
	if values.len == 0 {
		return math.inf(-1)
	}
	mut maximum := math.inf(-1)
	for v in values {
		if math.is_nan(v) {
			return math.nan()
		}
		if math.is_inf(v, 1) {
			return math.inf(1)
		}
		if v > maximum {
			maximum = v
		}
	}
	if maximum == math.inf(-1) {
		return math.inf(-1)
	}
	mut sum := 0.0
	for v in values {
		sum += math.exp(v - maximum)
	}
	return maximum + math.log(sum)
}

// logaddexp returns log(exp(a) + exp(b)) computed stably.
pub fn logaddexp(a f64, b f64) f64 {
	if math.is_nan(a) || math.is_nan(b) {
		return math.nan()
	}
	if math.is_inf(a, 1) || math.is_inf(b, 1) {
		return math.inf(1)
	}
	if a == math.inf(-1) {
		return b
	}
	if b == math.inf(-1) {
		return a
	}
	maximum := if a > b { a } else { b }
	return maximum + math.log(math.exp(a - maximum) + math.exp(b - maximum))
}
