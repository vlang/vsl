module signal

import math

fn filter_coefficients(values []f64, name string) ![]f64 {
	if values.len == 0 {
		return error('signal: ${name} coefficients must not be empty')
	}
	mut result := []f64{len: values.len}
	for i, value in values {
		if math.is_nan(value) || math.is_inf(value, 0) {
			return error('signal: ${name} coefficients must be finite')
		}
		result[i] = value
	}
	return result
}

// FilterState holds the delay-line state of a transposed direct-form-II
// digital filter. Coefficients follow the SciPy convention
// a[0]*y[n] + ... + a[q]*y[n-q] = b[0]*x[n] + ... + b[p]*x[n-p].
@[noinit]
pub struct FilterState {
pub:
	b []f64
	a []f64
mut:
	z []f64
}

// FilterState.new validates and normalizes coefficients so a[0] is one.
pub fn FilterState.new(b []f64, a []f64) !FilterState {
	checked_b := filter_coefficients(b, 'numerator') or {
		return err
	}
	checked_a := filter_coefficients(a, 'denominator') or {
		return err
	}
	lead := checked_a[0]
	if lead == 0.0 {
		return error('signal: a[0] must be non-zero')
	}
	mut normalized_b := []f64{len: checked_b.len}
	mut normalized_a := []f64{len: checked_a.len}
	for i, value in checked_b {
		normalized_b[i] = value / lead
		if math.is_nan(normalized_b[i]) || math.is_inf(normalized_b[i], 0) {
			return error('signal: normalized coefficients must be finite')
		}
	}
	for i, value in checked_a {
		normalized_a[i] = value / lead
		if math.is_nan(normalized_a[i]) || math.is_inf(normalized_a[i], 0) {
			return error('signal: normalized coefficients must be finite')
		}
	}
	order := (if checked_b.len > checked_a.len { checked_b.len } else { checked_a.len }) - 1
	return FilterState{
		b: normalized_b
		a: normalized_a
		z: []f64{len: order}
	}
}

// step advances the filter by one sample and returns y[n].
pub fn (mut state FilterState) step(sample f64) !f64 {
	if math.is_nan(sample) || math.is_inf(sample, 0) {
		return error('signal: input samples must be finite')
	}
	first_state := if state.z.len > 0 { state.z[0] } else { 0.0 }
	mut output := state.b[0] * sample + first_state
	for i in 0 .. state.z.len {
		next_x := if i + 1 < state.b.len { state.b[i + 1] * sample } else { 0.0 }
		next_y := if i + 1 < state.a.len { state.a[i + 1] * output } else { 0.0 }
		next_z := if i + 1 < state.z.len { state.z[i + 1] } else { 0.0 }
		state.z[i] = next_x + next_z - next_y
	}
	return output
}

// lfilter filters an entire buffer with zero initial state. For a non-zero or
// streaming start, construct a FilterState and call step directly.
pub fn lfilter(b []f64, a []f64, x []f64) ![]f64 {
	if x.len == 0 {
		return error('signal: input samples must not be empty')
	}
	mut state := FilterState.new(b, a) or {
		return err
	}
	mut output := []f64{len: x.len}
	for i, sample in x {
		output[i] = state.step(sample) or {
			return err
		}
	}
	return output
}
