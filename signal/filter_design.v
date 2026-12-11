module signal

import math

fn design_check(num_taps int, cutoff f64) ! {
	if num_taps < 1 {
		return error('signal: num_taps must be positive')
	}
	if math.is_nan(cutoff) || math.is_inf(cutoff, 0) || cutoff <= 0.0 || cutoff >= 0.5 {
		return error('signal: cutoff must be in (0, 0.5) cycles per sample')
	}
}

fn normalized_sinc(value f64) f64 {
	if value == 0.0 {
		return 1.0
	}
	return math.sin(math.pi * value) / (math.pi * value)
}

fn hamming_taps(n int) []f64 {
	if n == 1 {
		return [1.0]
	}
	mut window := []f64{len: n}
	for i in 0 .. n {
		window[i] = 0.54 - 0.46 * math.cos(2.0 * math.pi * f64(i) / f64(n - 1))
	}
	return window
}

// firwin_lowpass designs a linear-phase low-pass FIR filter with a Hamming
// window. `num_taps` coefficients are returned; `cutoff` is the -6 dB corner in
// cycles per sample and must lie strictly between 0 and 0.5 (the Nyquist
// frequency). The taps are symmetric and normalized to unit DC gain.
pub fn firwin_lowpass(num_taps int, cutoff f64) ![]f64 {
	design_check(num_taps, cutoff)!
	center := f64(num_taps - 1) / 2.0
	window := hamming_taps(num_taps)
	mut taps := []f64{len: num_taps}
	for i in 0 .. num_taps {
		taps[i] = 2.0 * cutoff * normalized_sinc(2.0 * cutoff * (f64(i) - center)) * window[i]
	}
	mut total := 0.0
	for tap in taps {
		total += tap
	}
	for i in 0 .. num_taps {
		taps[i] /= total
	}
	return taps
}

// firwin_highpass designs a linear-phase high-pass FIR filter by spectral
// inversion of the low-pass design. An odd tap count is required so the
// inversion has an exact center tap. `cutoff` is in cycles per sample and must
// lie strictly between 0 and 0.5. The taps are normalized to unit gain at the
// Nyquist frequency.
pub fn firwin_highpass(num_taps int, cutoff f64) ![]f64 {
	design_check(num_taps, cutoff)!
	if num_taps % 2 == 0 {
		return error('signal: high-pass design requires an odd tap count')
	}
	low := firwin_lowpass(num_taps, cutoff)!
	mut taps := []f64{len: num_taps}
	for i in 0 .. num_taps {
		taps[i] = -low[i]
	}
	taps[num_taps / 2] += 1.0
	mut nyquist_gain := 0.0
	for i, tap in taps {
		nyquist_gain += if i % 2 == 0 { tap } else { -tap }
	}
	for i in 0 .. num_taps {
		taps[i] /= nyquist_gain
	}
	return taps
}

// filtfilt applies the filter forward and then backward over odd-reflected
// padding, producing zero-phase output with squared magnitude response. The
// padding length is three times the longer coefficient array, so the input must
// be longer than that. Both runs start from zero state; the padding suppresses
// the edge transients.
pub fn filtfilt(b []f64, a []f64, x []f64) ![]f64 {
	if x.len == 0 {
		return error('signal: input samples must not be empty')
	}
	state := FilterState.new(b, a) or { return err }
	order := if state.b.len > state.a.len { state.b.len } else { state.a.len }
	padding := 3 * order
	if x.len <= padding {
		return error('signal: input length must exceed the padding length ${padding}')
	}
	mut padded := []f64{cap: x.len + 2 * padding}
	for i := padding; i > 0; i-- {
		padded << 2.0 * x[0] - x[i]
	}
	padded << x
	for i := x.len - 2; i >= x.len - 1 - padding; i-- {
		padded << 2.0 * x[x.len - 1] - x[i]
	}
	forward := lfilter(state.b, state.a, padded)!
	reversed_forward := forward.reverse()
	backward := lfilter(state.b, state.a, reversed_forward)!
	output := backward.reverse()
	return output[padding..output.len - padding]
}
