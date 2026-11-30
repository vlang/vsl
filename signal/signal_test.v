module signal

import math

fn assert_close(actual f64, expected f64, tolerance f64) {
	assert math.abs(actual - expected) < tolerance
}

fn test_windows_match_reference_values() {
	hann := hann_window(5, true)!
	assert_close(hann[0], 0.0, 1e-12)
	assert_close(hann[1], 0.5, 1e-12)
	assert_close(hann[2], 1.0, 1e-12)
	assert_close(hann[4], 0.0, 1e-12)

	periodic := hann_window(4, false)!
	assert_close(periodic[0], 0.0, 1e-12)
	assert_close(periodic[1], 0.5, 1e-12)
	assert_close(periodic[2], 1.0, 1e-12)
	assert_close(periodic[3], 0.5, 1e-12)

	hamming := hamming_window(5, true)!
	assert_close(hamming[0], 0.08, 1e-12)
	assert_close(hamming[1], 0.54, 1e-12)
	assert_close(hamming[2], 1.0, 1e-12)

	blackman := blackman_window(5, true)!
	assert_close(blackman[0], 0.0, 1e-12)
	assert_close(blackman[1], 0.34, 1e-12)
	assert_close(blackman[2], 1.0, 1e-12)

	bartlett := bartlett_window(5, true)!
	assert_close(bartlett[0], 0.0, 1e-12)
	assert_close(bartlett[1], 0.5, 1e-12)
	assert_close(bartlett[2], 1.0, 1e-12)

	assert boxcar_window(3)! == [f64(1.0), 1.0, 1.0]
	kaiser := kaiser_window(5, 0.0)!
	for value in kaiser {
		assert_close(value, 1.0, 1e-12)
	}
	assert hann_window(1, true)! == [f64(1.0)]
}

fn test_convolution_modes() {
	a := [f64(1.0), 2.0, 3.0]
	b := [f64(0.0), 1.0, 0.5]
	full := convolve(a, b, .full)!
	assert full.len == 5
	assert full == [f64(0.0), 1.0, 2.5, 4.0, 1.5]
	same := convolve(a, b, .same)!
	assert same.len == 3
	assert same == [f64(1.0), 2.5, 4.0]
	valid := convolve(a, b, .valid)!
	assert valid == [f64(2.5)]
}

fn test_correlation_reverses_kernel() {
	a := [f64(1.0), 2.0, 3.0]
	b := [f64(0.0), 1.0, 0.5]
	assert correlate(a, b, .full)! == [f64(0.5), 2.0, 3.5, 3.0, 0.0]
}

fn test_lfilter_matches_recurrence() {
	output := lfilter([f64(1.0)], [1.0, -0.5], [f64(1.0), 1.0, 1.0, 1.0])!
	assert output.len == 4
	assert_close(output[0], 1.0, 1e-12)
	assert_close(output[1], 1.5, 1e-12)
	assert_close(output[2], 1.75, 1e-12)
	assert_close(output[3], 1.875, 1e-12)
}

fn test_streaming_filter_matches_full_buffer() {
	b := [f64(0.2), 0.3, 0.1]
	a := [f64(1.0), -0.4, 0.1]
	mut input := []f64{len: 40}
	for i in 0 .. input.len {
		input[i] = math.sin(f64(i) * 0.3) + 0.1 * f64(i % 5)
	}
	whole := lfilter(b, a, input)!

	mut state := FilterState.new(b, a) or {
		assert false, 'filter state creation failed'
		return
	}
	mut streamed := []f64{len: input.len}
	for start in 0 .. 4 {
		for offset in 0 .. 10 {
			index := start * 10 + offset
			streamed[index] = state.step(input[index]) or {
				assert false, 'filter step failed'
				return
			}
		}
	}
	for i in 0 .. input.len {
		assert_close(streamed[i], whole[i], 1e-12)
	}
}

fn test_haar_roundtrip_and_energy() {
	values := [f64(3.0), 1.0, -2.0, 4.0]
	approximation, detail := haar_forward(values)!
	assert approximation.len == 2
	assert_close(approximation[0], (3.0 + 1.0) / math.sqrt(2.0), 1e-12)
	assert_close(detail[0], (3.0 - 1.0) / math.sqrt(2.0), 1e-12)
	reconstructed := haar_inverse(approximation, detail)!
	for i, value in values {
		assert_close(reconstructed[i], value, 1e-12)
	}

	mut energy := 0.0
	for value in values {
		energy += value * value
	}
	mut transformed_energy := 0.0
	for value in approximation {
		transformed_energy += value * value
	}
	for value in detail {
		transformed_energy += value * value
	}
	assert_close(transformed_energy, energy, 1e-12)
}

fn test_haar_odd_length_extends_last_sample() {
	approximation, detail := haar_forward([f64(1.0), 2.0, 3.0])!
	assert approximation.len == 2
	assert detail.len == 2
	reconstructed := haar_inverse(approximation, detail)!
	assert reconstructed.len == 4
	assert_close(reconstructed[2], 3.0, 1e-12)
	assert_close(reconstructed[3], 3.0, 1e-12)
}

fn test_rejects_non_positive_window_length() {
	hann_window(0, true) or {
		return
	}
	assert false, 'expected a non-positive window length to be rejected'
}

fn test_rejects_negative_beta() {
	kaiser_window(4, -1.0) or {
		return
	}
	assert false, 'expected a negative beta to be rejected'
}

fn test_rejects_empty_kernel() {
	convolve([f64(1.0)], [], .full) or {
		return
	}
	assert false, 'expected an empty kernel to be rejected'
}

fn test_rejects_zero_lead() {
	lfilter([f64(1.0)], [f64(0.0)], [f64(1.0)]) or {
		return
	}
	assert false, 'expected a zero a[0] to be rejected'
}

fn test_rejects_empty_haar_input() {
	haar_forward([]) or {
		return
	}
	assert false, 'expected an empty wavelet input to be rejected'
}

fn test_rejects_mismatched_haar_inputs() {
	haar_inverse([f64(1.0)], []) or {
		return
	}
	assert false, 'expected mismatched Haar inputs to be rejected'
}

// Regression: finding 1 -- a tiny non-zero denominator lead is a valid filter.
fn test_filter_accepts_small_nonzero_lead() {
	mut state := FilterState.new([f64(1e-301)], [f64(1e-301)]) or {
		assert false, 'a small non-zero a[0] must be accepted: ${err}'
		return
	}
	assert_close(state.step(1.0)!, 1.0, 1e-12)
}

// Regression: finding 2 -- normalization overflow must be rejected, not returned as Inf.
fn test_filter_rejects_non_finite_normalized_coefficients() {
	FilterState.new([f64(1e200)], [f64(1e-200)]) or {
		return
	}
	assert false, 'numerator normalization overflow must be rejected'
}

fn test_filter_rejects_non_finite_normalized_denominator() {
	FilterState.new([f64(1.0)], [f64(1e-200), 1e200]) or {
		return
	}
	assert false, 'denominator normalization overflow must be rejected'
}

fn test_lfilter_rejects_non_finite_normalized_coefficients() {
	lfilter([f64(1e200)], [f64(1e-200)], [f64(0.0)]) or {
		return
	}
	assert false, 'lfilter must reject normalization overflow'
}

// Regressions: findings 3 and 5 -- Haar entrypoints reject non-finite samples.
fn test_haar_forward_rejects_nan() {
	haar_forward([math.nan()]) or {
		return
	}
	assert false, 'haar_forward must reject NaN input'
}

fn test_haar_forward_rejects_infinity() {
	haar_forward([math.inf(1)]) or {
		return
	}
	assert false, 'haar_forward must reject infinite input'
}

fn test_haar_inverse_rejects_nan_approximation() {
	haar_inverse([math.nan()], [f64(0.0)]) or {
		return
	}
	assert false, 'haar_inverse must reject NaN approximation'
}

fn test_haar_inverse_rejects_infinite_detail() {
	haar_inverse([f64(1.0)], [math.inf(1)]) or {
		return
	}
	assert false, 'haar_inverse must reject infinite detail'
}

// Regression: finding 6 -- scale operands before adding/subtracting.
fn test_haar_forward_avoids_intermediate_overflow() {
	approximation, detail := haar_forward([f64(1e308), 1e308]) or {
		assert false, 'unexpected error: ${err}'
		return
	}
	assert_close(approximation[0], math.sqrt(2.0) * 1e308, 1e294)
	assert_close(detail[0], 0.0, 1e292)
	opposite, opposite_detail := haar_forward([f64(1e308), -1e308])!
	assert_close(opposite[0], 0.0, 1e292)
	assert_close(opposite_detail[0], math.sqrt(2.0) * 1e308, 1e294)
}

fn test_haar_inverse_avoids_intermediate_overflow() {
	reconstructed := haar_inverse([f64(1e308)], [f64(1e308)]) or {
		assert false, 'unexpected error: ${err}'
		return
	}
	assert_close(reconstructed[0], math.sqrt(2.0) * 1e308, 1e294)
	assert_close(reconstructed[1], 0.0, 1e292)
	difference := haar_inverse([f64(1e308)], [f64(-1e308)])!
	assert_close(difference[0], 0.0, 1e292)
	assert_close(difference[1], math.sqrt(2.0) * 1e308, 1e294)
}

fn reference_bessel_i0(x f64) f64 {
	mut term := 1.0
	mut total := 1.0
	quarter := x * x / 4.0
	for k := 1; k <= 1000; k++ {
		term *= quarter / f64(k * k)
		total += term
		if term < total * 1e-18 {
			break
		}
	}
	return total
}

// Regressions: findings 7 and 8 -- Kaiser uses a convergent, overflow-safe ratio.
fn test_kaiser_large_beta_keeps_finite_center() {
	values := kaiser_window(3, 1e200) or {
		assert false, 'unexpected error: ${err}'
		return
	}
	assert values.len == 3
	assert_close(values[1], 1.0, 1e-12)
	for value in values {
		assert !math.is_nan(value) && !math.is_inf(value, 0)
	}
}

fn test_kaiser_max_beta_keeps_finite_center() {
	values := kaiser_window(3, 1e308) or {
		assert false, 'unexpected error: ${err}'
		return
	}
	assert values.len == 3
	assert_close(values[1], 1.0, 1e-12)
	assert_close(values[0], 0.0, 1e-12)
	assert_close(values[2], 0.0, 1e-12)
	for value in values {
		assert !math.is_nan(value) && !math.is_inf(value, 0)
	}
}

fn test_kaiser_large_beta_converges() {
	values := kaiser_window(101, 1000.0) or {
		assert false, 'unexpected error: ${err}'
		return
	}
	assert_close(values[50], 1.0, 1e-12)
	for value in values {
		assert !math.is_nan(value) && !math.is_inf(value, 0)
	}
	for i in 1 .. 50 {
		assert values[i - 1] <= values[i] + 1e-12
	}
}

fn test_kaiser_matches_bessel_ratio_at_large_beta() {
	beta := 100.0
	values := kaiser_window(9, beta)!
	for i, value in values {
		position := 2.0 * f64(i) / 8.0 - 1.0
		expected := reference_bessel_i0(beta * math.sqrt(1.0 - position * position)) / reference_bessel_i0(beta)
		assert_close(value, expected, 1e-9)
	}
}
