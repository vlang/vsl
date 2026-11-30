module signal

import math

// ConvolveMode selects the output-length convention.
pub enum ConvolveMode {
	full
	same
	valid
}

fn finite_sequence(values []f64, name string) ! {
	if values.len == 0 {
		return error('signal: ${name} must not be empty')
	}
	for value in values {
		if math_is_non_finite(value) {
			return error('signal: ${name} must contain only finite values')
		}
	}
}

fn math_is_non_finite(value f64) bool {
	return math.is_nan(value) || math.is_inf(value, 0)
}

fn full_convolution(a []f64, b []f64) ![]f64 {
	finite_sequence(a, 'first sequence') or {
		return err
	}
	finite_sequence(b, 'second sequence') or {
		return err
	}
	mut result := []f64{len: a.len + b.len - 1}
	for i, first in a {
		for j, second in b {
			result[i + j] += first * second
		}
	}
	return result
}

// convolve computes the direct finite convolution of a and b. `full` returns
// length len(a)+len(b)-1, `same` returns len(a) centered in the full result,
// and `valid` returns the overlap-only region. No padding or normalization is
// applied.
pub fn convolve(a []f64, b []f64, mode ConvolveMode) ![]f64 {
	full := full_convolution(a, b) or {
		return err
	}
	match mode {
		.full {
			return full
		}
		.same {
			start := (b.len - 1) / 2
			return full[start..start + a.len]
		}
		.valid {
			if a.len >= b.len {
				return full[b.len - 1..a.len]
			}
			return full[a.len - 1..b.len]
		}
	}
	return full
}

// correlate computes cross-correlation of a and b by convolving a with the
// reversed kernel. The mode conventions match convolve.
pub fn correlate(a []f64, b []f64, mode ConvolveMode) ![]f64 {
	mut reversed := []f64{len: b.len}
	for i, value in b {
		reversed[b.len - 1 - i] = value
	}
	return convolve(a, reversed, mode)
}
